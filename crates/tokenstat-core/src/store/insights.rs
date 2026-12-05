// SPDX-License-Identifier: LicenseRef-tokenstat-source-available

//! Build the Insights leaderboards from one archive cursor. Reading in session
//! order makes a change of session sufficient to count distinct sessions in
//! each bucket. SQLite can spill its sort to disk.

use super::{GroupBy, Query, SplitBucket, Store, Totals};
use crate::engine::{PricedBucket, fold_priced_source_buckets, fold_split_source_keys};
use crate::error::CoreError;
use crate::model::Counters;
use crate::pricing::{EquivalentValue, PriceTable, Rates, display_usage_model_id};
use std::collections::{HashMap, HashSet};

pub(crate) const GROUPS: [GroupBy; 6] = [
    GroupBy::Day,
    GroupBy::Model,
    GroupBy::Project,
    GroupBy::Source,
    GroupBy::Profile,
    GroupBy::Session,
];
pub(crate) const SESSION_LIMIT: usize = 80;
// On unusual archives let the original disk-backed GROUP BY handle large
// cardinalities. Count retained keys and per-model accumulators, not events.
const MAX_PRICE_SLICES: usize = 100_000;
const MAX_KEY_BYTES: usize = 8 * 1024 * 1024;

#[derive(Clone, Default)]
struct Amount {
    sums: [i64; 5],
    missing: u8,
    rank: i64,
}

impl Amount {
    fn read(row: &rusqlite::Row<'_>) -> rusqlite::Result<Option<Self>> {
        let mut amount = Self::default();
        for i in 0..5 {
            match row.get::<_, Option<i64>>(6 + i)? {
                Some(n) if n >= 0 => {
                    let Some(rank) = amount.rank.checked_add(n) else {
                        return Ok(None);
                    };
                    amount.rank = rank;
                    amount.sums[i] = n;
                }
                Some(_) => return Ok(None),
                None => amount.missing |= 1 << i,
            }
        }
        Ok(Some(amount))
    }

    fn add(&mut self, other: &Self) -> Option<()> {
        // With nonnegative counters, the checked token rank also bounds every
        // individual SQL SUM. SQLite handles its own overflow/REAL promotion
        // when an archive exceeds that range.
        self.rank = self.rank.checked_add(other.rank)?;
        self.missing |= other.missing;
        for (sum, n) in self.sums.iter_mut().zip(other.sums) {
            *sum += n;
        }
        Some(())
    }

    fn counters(&self) -> Counters {
        let field = |i: usize| (self.missing & (1 << i) == 0).then_some(self.sums[i] as u64);
        Counters {
            input_fresh: field(0),
            cache_read: field(1),
            cache_write_5m: field(2),
            cache_write_1h: field(3),
            output: field(4),
        }
    }
}

// A model's resolved rates are shared by all of its day/project/session rows.
struct Model {
    name: String,
    rates: Option<Rates>,
    estimated: bool,
    local: bool,
}

impl Model {
    fn resolve(key: &str, prices: &PriceTable) -> Self {
        let name = display_usage_model_id(key);
        let rates = prices.rates_for(&name);
        let estimated = rates.is_some() && prices.is_estimate(&name);
        let local = prices.is_local(&name);
        Self {
            name,
            rates,
            estimated,
            local,
        }
    }
}

#[derive(Default)]
struct Aggregate {
    total: Amount,
    events: u64,
    sessions: u64,
    last_session: u64,
}
impl Aggregate {
    fn add(&mut self, serial: u64, event: &Amount) -> Option<()> {
        if self.last_session != serial {
            self.sessions += 1;
            self.last_session = serial;
        }
        self.events += 1;
        self.total.add(event)
    }
}

#[derive(Default)]
struct Bucket {
    aggregate: Aggregate,
    models: HashMap<usize, Amount>,
}

impl Bucket {
    fn add(&mut self, session: u64, model: usize, event: &Amount) -> Option<()> {
        self.aggregate.add(session, event)?;
        self.models.entry(model).or_default().add(event)
    }

    fn price(self, key: String, models: &[Model]) -> Option<PricedBucket> {
        let mut missing = Vec::new();
        let mut micros = 0_i64;
        let mut estimated = false;
        let mut local = true;
        for (i, sum) in self.models {
            let model = &models[i];
            local &= model.local;
            if let Some(rates) = model.rates {
                let v = EquivalentValue::from_rates(rates, &sum.counters()).micros();
                // A custom negative rate can make saturating addition depend
                // on SQL's split order.
                if v < 0 {
                    return None;
                }
                micros = micros.saturating_add(v);
                estimated |= model.estimated;
            } else {
                missing.push((sum.rank, &model.name));
            }
        }
        missing.sort_unstable_by_key(|(rank, _)| std::cmp::Reverse(*rank));
        // SQLite leaves ties between equally ranked models unspecified. Let
        // its existing report preserve that order when two names are visible.
        if missing
            .windows(2)
            .any(|pair| pair[0].0 == pair[1].0 && pair[0].1 != pair[1].1)
        {
            return None;
        }
        let mut unpriced_models = Vec::new();
        let mut seen = HashSet::new();
        for (_, name) in missing {
            if seen.insert(name) {
                unpriced_models.push(name.clone());
            }
        }
        Some(PricedBucket {
            key,
            counters: self.aggregate.total.counters(),
            events: self.aggregate.events,
            sessions: self.aggregate.sessions,
            value: EquivalentValue::from_micros(micros),
            estimated,
            unpriced_models,
            local,
        })
    }
}

#[derive(Default)]
struct Dimension {
    keys: HashMap<String, usize>,
    buckets: Vec<Bucket>,
    slices: usize,
    prices_omitted: bool,
}

impl Dimension {
    fn id(&mut self, key: &str, key_bytes: &mut usize) -> Option<usize> {
        if let Some(id) = self.keys.get(key) {
            return Some(*id);
        }
        *key_bytes = key_bytes.checked_add(key.len())?;
        if *key_bytes > MAX_KEY_BYTES {
            return None;
        }
        let id = self.keys.len();
        self.keys.insert(key.to_owned(), id);
        if !self.prices_omitted {
            self.buckets.push(Bucket::default());
        }
        Some(id)
    }

    fn finish(
        mut self,
        limit: Option<usize>,
        group: GroupBy,
        models: &[Model],
    ) -> Option<Vec<PricedBucket>> {
        if self.prices_omitted {
            return None;
        }
        let mut keys: Vec<_> = self.keys.into_iter().collect();
        if group == GroupBy::Day {
            keys.sort_unstable_by(|a, b| a.0.cmp(&b.0));
        } else {
            keys.sort_unstable_by_key(|(_, id)| {
                std::cmp::Reverse(self.buckets[*id].aggregate.total.rank)
            });
            let ordered = if group == GroupBy::Source {
                keys.len()
            } else {
                limit.unwrap_or(keys.len())
            };
            if keys.windows(2).take(ordered).any(|p| {
                self.buckets[p[0].1].aggregate.total.rank
                    == self.buckets[p[1].1].aggregate.total.rank
            }) {
                return None;
            }
        }
        if group != GroupBy::Source {
            keys.truncate(limit.unwrap_or(keys.len()));
        }
        let mut rows: Vec<_> = keys
            .into_iter()
            .map(|(key, i)| std::mem::take(&mut self.buckets[i]).price(key, models))
            .collect::<Option<_>>()?;
        if group == GroupBy::Source {
            rows = fold_priced_source_buckets(rows);
            rows.truncate(limit.unwrap_or(rows.len()));
        }
        Some(rows)
    }
}

#[derive(Default)]
struct SessionLeaders {
    key: Option<String>,
    current: Bucket,
    rows: Vec<(i64, Option<PricedBucket>)>,
    serial: u64,
    floor: i64,
    retained_text_bytes: usize,
}

impl SessionLeaders {
    fn finish_current(&mut self, models: &[Model]) -> Option<()> {
        let text_bytes = |row: &PricedBucket| {
            row.key.len()
                + row
                    .unpriced_models
                    .iter()
                    .map(|name| name.len() + std::mem::size_of::<String>())
                    .sum::<usize>()
        };
        if let Some(key) = self.key.take() {
            let bucket = std::mem::take(&mut self.current);
            let rank = bucket.aggregate.total.rank;
            if rank >= self.floor {
                let row = bucket.price(key, models);
                self.retained_text_bytes += row.as_ref().map_or(0, &text_bytes);
                self.rows.push((rank, row));
                // The extra row preserves a tie straddling the LIMIT boundary.
                if self.rows.len() == 2 * (SESSION_LIMIT + 1) {
                    self.rows
                        .sort_unstable_by_key(|(rank, _)| std::cmp::Reverse(*rank));
                    self.rows.truncate(SESSION_LIMIT + 1);
                    self.floor = self.rows[SESSION_LIMIT].0;
                    self.retained_text_bytes = self
                        .rows
                        .iter()
                        .filter_map(|(_, row)| row.as_ref())
                        .map(text_bytes)
                        .sum();
                }
            }
        }
        (self.retained_text_bytes <= MAX_KEY_BYTES).then_some(())
    }
    fn finish(mut self, models: &[Model]) -> Option<Vec<PricedBucket>> {
        self.finish_current(models)?;
        self.rows
            .sort_unstable_by_key(|(rank, _)| std::cmp::Reverse(*rank));
        if self
            .rows
            .windows(2)
            .take(SESSION_LIMIT)
            .any(|p| p[0].0 == p[1].0)
        {
            return None;
        }
        self.rows
            .into_iter()
            .take(SESSION_LIMIT)
            .map(|(_, row)| row)
            .collect()
    }
}

#[derive(Default)]
pub(crate) struct InsightsScan {
    pub(crate) boards: [Option<Vec<PricedBucket>>; 6],
    pub(crate) totals: Option<Totals>,
    pub(crate) project_harnesses: Option<Vec<SplitBucket>>,
}

fn project_harnesses(
    pairs: HashMap<(usize, usize), Aggregate>,
    projects: &Dimension,
    sources: &Dimension,
) -> Option<Vec<SplitBucket>> {
    let names = |dimension: &Dimension| {
        let mut names = vec![String::new(); dimension.keys.len()];
        for (name, id) in &dimension.keys {
            names[*id] = name.clone();
        }
        names
    };
    let project_names = names(projects);
    let source_names = names(sources);
    let mut rows: Vec<_> = pairs.into_iter().collect();
    rows.sort_unstable_by(|((a, _), x), ((b, _), y)| {
        project_names[*b]
            .cmp(&project_names[*a])
            .then_with(|| y.total.rank.cmp(&x.total.rank))
    });
    if rows
        .windows(2)
        .any(|p| (p[0].0).0 == (p[1].0).0 && p[0].1.total.rank == p[1].1.total.rank)
    {
        return None;
    }
    let rows = rows
        .into_iter()
        .map(|((project, source), agg)| SplitBucket {
            key: project_names[project].clone(),
            split: source_names[source].clone(),
            counters: agg.total.counters(),
            events: agg.events,
            sessions: agg.sessions,
        })
        .collect();
    Some(fold_split_source_keys(
        rows,
        GroupBy::Project,
        GroupBy::Source,
    ))
}

impl Store {
    pub(crate) fn insights_read_transaction(
        &self,
    ) -> rusqlite::Result<Option<rusqlite::Transaction<'_>>> {
        self.conn
            .is_autocommit()
            .then(|| self.conn.unchecked_transaction())
            .transpose()
    }

    /// A missing dimension uses the normal report for that dimension. A global
    /// fallback releases the working set before running those SQL queries.
    pub(crate) fn insights_scan(
        &self,
        q: &Query,
        prices: &PriceTable,
    ) -> Result<InsightsScan, CoreError> {
        self.insights_scan_with_budget(q, prices, MAX_PRICE_SLICES)
    }

    fn insights_scan_with_budget(
        &self,
        q: &Query,
        prices: &PriceTable,
        slice_budget: usize,
    ) -> Result<InsightsScan, CoreError> {
        let (where_sql, args) = Self::where_clause(q);
        let sql = format!(
            "SELECT local_date, model, project, source, COALESCE(profile_id,'system'), session,
                input_fresh, cache_read, cache_write_5m, cache_write_1h, output
                FROM event{where_sql} ORDER BY session"
        );
        let mut stmt = self.conn.prepare(&sql)?;
        let mut rows = stmt.query(rusqlite::params_from_iter(&args))?;
        let mut dimensions: [Dimension; 5] = Default::default();
        let mut leaders = SessionLeaders::default();
        let mut prices_by_id = Vec::new();
        let mut total = Aggregate::default();
        let mut harnesses: Option<HashMap<(usize, usize), Aggregate>> = Some(HashMap::new());
        let mut slices = 0;
        let mut omitted_report = false;
        let mut key_bytes = 0;
        while let Some(row) = rows.next()? {
            let Some(amount) = Amount::read(row)? else {
                return Ok(Default::default());
            };
            let text = |i: usize| {
                row.get_ref(i)?.as_str().map_err(|e| {
                    rusqlite::Error::FromSqlConversionFailure(
                        i,
                        rusqlite::types::Type::Text,
                        Box::new(e),
                    )
                })
            };
            let session = text(5)?;
            if leaders.key.as_deref() != Some(session) {
                if leaders.finish_current(&prices_by_id).is_none() {
                    return Ok(Default::default());
                }
                // Keep long identifiers from accumulating in the bounded top list.
                if session.len() > 64 * 1024 {
                    return Ok(Default::default());
                }
                leaders.key = Some(session.to_owned());
                leaders.serial += 1;
            }
            let mut ids = [0usize; 5];
            for (i, dim) in dimensions.iter_mut().enumerate() {
                let Some(id) = dim.id(text(i)?, &mut key_bytes) else {
                    return Ok(Default::default());
                };
                ids[i] = id;
            }
            let model = ids[1];
            if model == prices_by_id.len() {
                prices_by_id.push(Model::resolve(text(1)?, prices));
            }
            if leaders
                .current
                .add(leaders.serial, model, &amount)
                .is_none()
            {
                return Ok(Default::default());
            }
            for (dim, id) in dimensions.iter_mut().zip(ids) {
                if dim.prices_omitted {
                    continue;
                }
                let bucket = &mut dim.buckets[id];
                let before = bucket.models.len();
                if bucket.add(leaders.serial, model, &amount).is_none() {
                    return Ok(Default::default());
                }
                let added = bucket.models.len() - before;
                dim.slices += added;
                slices += added;
            }
            if total.add(leaders.serial, &amount).is_none() {
                return Ok(Default::default());
            }
            if let Some(pairs) = &mut harnesses
                && pairs
                    .entry((ids[2], ids[3]))
                    .or_default()
                    .add(leaders.serial, &amount)
                    .is_none()
            {
                return Ok(Default::default());
            }
            while slices + harnesses.as_ref().map_or(0, HashMap::len) > slice_budget {
                let pair_count = harnesses.as_ref().map_or(0, HashMap::len);
                // Release the most expensive report; independent totals and
                // manageable leaderboards can finish from the same cursor.
                let largest = dimensions
                    .iter_mut()
                    .max_by_key(|dim| dim.slices)
                    .expect("five dimensions");
                if largest.slices >= pair_count {
                    slices -= largest.slices;
                    largest.slices = 0;
                    largest.buckets = Vec::new();
                    largest.prices_omitted = true;
                } else {
                    harnesses = None;
                }
                omitted_report = true;
            }
            if omitted_report
                && dimensions.iter().map(|d| d.keys.len()).sum::<usize>() > slice_budget
            {
                return Ok(Default::default());
            }
        }
        let dates = &dimensions[0].keys;
        let totals = Totals {
            counters: if total.events == 0 {
                Counters::default()
            } else {
                total.total.counters()
            },
            events: total.events,
            sessions: total.sessions,
            days: dates.len() as u64,
            first_date: dates.keys().min().cloned(),
            last_date: dates.keys().max().cloned(),
        };
        let project_harnesses =
            harnesses.and_then(|pairs| project_harnesses(pairs, &dimensions[2], &dimensions[3]));
        let mut boards: [Option<Vec<PricedBucket>>; 6] = Default::default();
        for (i, dim) in dimensions.into_iter().enumerate() {
            boards[i] = dim.finish(q.limit.map(|v| v as usize), GROUPS[i], &prices_by_id);
        }
        boards[5] = leaders.finish(&prices_by_id);
        Ok(InsightsScan {
            boards,
            totals: Some(totals),
            project_harnesses,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_dense_dimension_falls_back_without_discarding_independent_reports() {
        let prices = PriceTable::parse(r#"{"effective_from":"2026-01-01","models":[]}"#).unwrap();
        let query = Query {
            limit: Some(1),
            ..Query::default()
        };
        for (model, source, project, drops_project, drops_harnesses, full_fallback) in [
            (
                "'model-' || (i%6)",
                "'codex'",
                "'p' || (i/6)",
                true,
                false,
                false,
            ),
            (
                "'model'",
                "'source-' || (i%6)",
                "'p' || (i/6)",
                false,
                true,
                false,
            ),
            ("'model'", "'codex'", "'p' || i", true, true, true),
        ] {
            let store = Store::open_in_memory().unwrap();
            store
                .conn
                .execute_batch(&format!(
                    "WITH RECURSIVE seed(i) AS (
                SELECT 0 UNION ALL SELECT i+1 FROM seed WHERE i<119
            ) INSERT INTO event SELECT CAST(printf('%032x',i) AS BLOB),{source},1700000000000,
                '2023-11-14',0,{model},'session',{project},1,0,0,0,i,'plan','exact',NULL FROM seed"
                ))
                .unwrap();
            let scan = store
                .insights_scan_with_budget(&query, &prices, 75)
                .unwrap();
            assert_eq!(scan.totals.is_none(), full_fallback);
            assert_eq!(scan.boards[2].is_none(), drops_project);
            assert_eq!(scan.project_harnesses.is_none(), drops_harnesses);
            for board in [0, 1, 3, 4, 5] {
                assert_eq!(scan.boards[board].is_none(), full_fallback);
            }
            if let Some(totals) = scan.totals {
                assert_eq!(totals, store.totals(&query).unwrap());
            }
        }
    }
}
