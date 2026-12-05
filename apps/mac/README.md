# tokenstat Apple apps

The SwiftUI app shares its sources between macOS, iOS and iPadOS. Minimum versions are macOS 14, iOS 17 and watchOS 10. XcodeGen generates the projects from `project.yml`; generated projects are not committed.

## Local builds

Install Xcode and XcodeGen, then build the Rust FFI framework and generate the project:

```sh
scripts/build-ffi-xcframework.sh
xcodegen generate --spec apps/mac/project.yml
```

Open `apps/mac/Tokenstat.xcodeproj` and select the Tokenstat scheme and a Mac, iPhone or iPad destination. The iPhone app embeds the paired TokenstatWatch app and its complication extension. Regenerate after changing sources or the project specification. Use a destination instead of a global `-sdk` override when building the iPhone scheme, so embedded Watch targets retain their watchOS SDK.

## macOS performance goals

Use an optimized build on Apple silicon. Measure from input to the first usable frame, and record local and remote chat results separately.

| Interaction | p95 target |
| --- | ---: |
| Navigation, inspector toggle, or section switch | 100 ms to visible content |
| Reopen a chat with a cached transcript | 100 ms to visible messages |
| Open a chat on the local host without a cached transcript | 300 ms to visible messages |
| Main-thread work during navigation, scrolling, and streaming | 16.7 ms per run-loop turn |

Repeat each interaction at least 30 times. Include same-project and cross-project switches, long chats with mixed row heights, and streaming while reading earlier messages. Capture first usable content with Instruments and use `TranscriptProbe` for main run-loop work and chat page readiness. Readiness ends before drawing, so report it separately from visible latency. Track turns over 33 ms and investigate any over 100 ms.

For a repeatable Mac comparison, build and run `scripts/tests/benchmark-mac-chat-switch.swift` using the commands at the top of the file. It switches between two chosen chats in one test window and reports the Accessibility press duration and the time until the captured transcript resembles the destination. A partial transcript can become readable earlier.

### Apple app performance targets

Target a 2× improvement in p95 latency from the measured baseline for the slow interactions in each area. Record the device, OS, build, test data, and cold or warm state. Track frame time, preparation time, main-thread work, and request counts separately so a faster component can be checked against the time people experience. Use the signed-in iPhone 17 simulator for shared iOS and iPadOS engine benchmarks, including the real paired machine and its chat history.

| Area | Measure on |
| --- | --- |
| Sidebar, menus, buttons, and window controls | Mac with large chat histories and wide and narrow windows |
| Browser and project navigation | Mac, switching projects with an open page and returning to it |
| Machine connection and project selection | iPhone and iPad, from selecting a host to a usable project list, for cold, warm, and offline hosts |
| Chat, scrollback, and gallery | Mac, iPhone, and iPad with long transcripts, a live reply, and several images |
| Home activity and Insights | Mac, iPhone, and iPad with large date ranges, refreshed data, and changes in window size |

Launch with `--client-connection-log` to record pairing, tunnel, access, project directory, and optional details timings when opening a paired machine. The log uses an anonymous identifier for each attempt.

For an activity-grid comparison, launch with `--native-heatmap-rendering` to use Canvas on Mac or with `--metal-heatmap-rendering` to enable the Metal activity grid on iPhone and iPad.

### Chat rendering checks

On supported Macs, iPhones, and iPads, the chat backdrop, eligible settled prose, supported gallery images, and the sending animation use Metal by default. SwiftUI supplies the sidebar and chat controls. WebKit supplies the embedded browser and charts. The terminal uses SwiftTerm's Metal renderer.

Launch with `--native-chat-rendering` for a comparison of chat renderers. Use `--metal-chat-rendering` to force Canvas for small chart plots. Add `--metal-chat-log` to collect render timings. Compare a cold open, a warm reopen after visiting another chat, a scrollback sweep, and an active reply while reading earlier messages.

For preload checks, hover a chat before opening it, then switch to another section in a project and return to Chats. In a local project, open Files after briefly staying in another section and check that the root list is ready. Repeat after switching projects to check that warmed results stay scoped to their source.

On macOS, iPhone, and iPad, check links and selection, plan updates, image open and gallery paging with zoom, chart point inspection and exports, and light and dark backgrounds. Keep the separate timings for glyph preparation, CPU frame work, and visible presentation.

## Mac appearance and custom themes

Open your account settings and find **Appearance**. **Auto** follows macOS.
**Light** and **Dark** stay fixed. **OLED** uses black for the app's main
surfaces and keeps the accents from your selected color theme. Default, Ink,
Ember and Aurora work in every mode. In OLED mode the sidebar is opaque.

### Ask an agent to make a theme

Choose **Copy agent prompt** and paste it into your preferred coding agent.
Describe your colors or give the agent a reference image. The prompt includes
the current palette and asks the agent to show its proposed colors before it
writes a JSON file. Choose **Import theme…** to open and apply that file.

Import a custom theme with the same name to update it. Keep a copy of the JSON
file if you want to share it or use it on another Mac. To remove a theme,
select its swatch and choose **Remove theme**.

### Theme file format

Use version `1`, a name between 1 and 40 characters, and seven opaque
`#RRGGBB` colors in both `light` and `dark`. The copied prompt includes a
complete example. The theme controls the main surfaces, borders, selection,
and two accents. The app uses system text styles, so surfaces and selections
must stay light in the light palette and dark in the dark palette. Accent and
secondary colors need a contrast ratio of at least 4.5:1 on the background,
sidebar, and panel. The app reads colors from the file and applies them locally.

## Shortcuts, Siri and discovery

Shortcuts expose Open Screen, Open Project, Usage, Refresh, Search and Activity Streak. Screens include Home, Workspaces, Insights, Devices, SSH, Account and Search. Project actions can open Terminals, Chats, Changes, History, Pull Requests, Tasks, Notes, Workflows, Automations, Files or Browser. Search accepts a query and opens the existing app search interface.

Usage attempts a fresh load and returns US dollars at list rates, the selected scope and the last successful update time. Cached values remain available offline. Projects are scoped to the current account, indexed for Spotlight on supported systems, and removed from discovery after sign-out or revocation. The Xcode 27 SDK adds Apple's system content-opening and search schemas while retaining regular App Intents on older systems. Navigation actions open existing app flows; they do not execute terminal commands or agents.

## Widgets and controls

Plan Limits has a dynamic provider picker: choose one or several available readings, or leave it empty for all available providers. Circle and bar layouts show used allowance rather than remaining allowance. Choose Highest usage, 5-hour, Weekly, both or All windows. Both displays a separate reading for each available period, with four circles fitting in a small widget. Missing periods stay unknown, and general/primary quotas take precedence over model-specific windows. Providers are discovered from the account's shared readings, including new providers without changing the widget. A computer must enable **Share with my devices** in Plan limits for its observations to reach the phone. Background provider fetches follow the account plan's sync interval, with a five-minute floor and hourly fallback; the Mac widget publisher checks the local cache once a minute and reloads only when readings change. Readings retain their observation and reset times; an expired window becomes unknown until refreshed, never a synthetic zero. Saved selections are scoped to the account. Small widgets show up to four circles or three summaries, medium up to four circles or three providers, and large up to nine circles or three detailed bars. Additional hidden readings are counted in the header. The age appears once in a compact footer; it does not tick every second. Refresh shows native waiting feedback, a brief success check or a retry indicator.


Usage at a Glance supports small, medium and large sizes on Mac, iPhone and iPad, extra-large on iPad, and circular, rectangular and inline iOS Lock Screen accessories. Configure Today or Last 7 Days, toggle **Show charts** to keep just the totals, and choose Automatic, Light, Dark, Clean (glass) or Black appearance. Accent tints include tokenstat, Teal, Orange, Pink and Monochrome. Black uses a pure black background and light text; Clean follows the system's light/dark scheme with a translucent material. The settings are named **Full-color style** and **Full-color accent**: they apply when the Home Screen uses normal full-color widgets. In Clear or Tinted Home Screen modes, Apple removes widget backgrounds and chooses glass/tint colors, so selecting Light, Dark or Black cannot override that system mode. Full-color widgets use the selected appearance and tint; system-tinted, clear and accessory widgets respect system rendering. Backgrounds remain removable so the system can supply its own glass. Refresh buttons invoke the containing app to fetch usage, with update failures preserving the last successful figures.

Open tokenstat provides a configurable screen or favorite project in small, and screen/project links in medium and large. Circular and rectangular Lock Screen launchers open that same configured destination. The selected screen is included in larger layouts. Widgets, complications and Quick Access controls share the tokenstat three-bar symbol, using the same geometry as the app logo. Quick Access controls support Control Center on iOS 18 and macOS 26, plus supported iOS Lock Screen slots and the Action button. App Shortcut tiles require SF Symbols and use action-specific icons.

On iPhone, an active conversation or terminal observed in the foreground starts a Live Activity
on compatible hosts (protocol 31+ for chats, 32+ for terminals). Foreground reconciliation
retries after connection recovery and keeps quiet sessions current. Lock Screen and Dynamic Island layouts show
the tokenstat mark, elapsed time and working/waiting/completed state. Tapping opens
the exact conversation or terminal. Terminal idle/attention states wait for you; elapsed time
uses the host's process spawn time and survives reattachment. Completion stays briefly; sign-out and computer revocation
remove the activity. Disabled Live Activities or system limits leave chat usable.
Status transitions respect Reduce Motion and the always-on display. Background
updates use the host's bounded status queue and the website's activity-specific
APNs transport; they require the matching host/client/backend deployment and APNs
configuration. Push content carries only opaque work keys, revisions,
fixed phases and timestamps, never project names, commands or transcript text. Project names
are stored in the phone's local activity attributes. Disconnected activities become
stale rather than claiming that a run is still working.

Further Apple integrations include onscreen project context for Siri (entity
annotations/action donations) and task/note entities with focused Shortcuts actions.
See Apple's [contextual cues guidance](https://developer.apple.com/documentation/appintents/providing-contextual-cues-to-apple-intelligence-and-siri).

Snapshots contain aggregate activity, dated provider/window percentages, and project names/device labels, never credentials, paths, messages or drafts. They update after successful app loads. Extensions do not establish host connections. Partial or locked weeks display unavailable totals instead of a misleading sum. Midnight timeline entries prevent yesterday's value from becoming today's value. Account leases reject late asynchronous publications, and sign-out clears shared data.

## Apple Watch

The paired Watch app focuses on Activity (Today/Week), Plan limits and actionable Requests, using tokenstat colors and the three-bar logo. It receives dated snapshots through WatchConnectivity and can refresh from a reachable iPhone using the white sync arrow. First-run and reconnect instructions ask you to open tokenstat on the paired iPhone, sign in and keep it nearby. Allowance cards show the observed percentage, reset time and cache age; expired windows require a refresh. Watch Shortcuts open these three screens or read today's last synced usage. Existing saved project Shortcuts explain that projects open on the iPhone. Circular, rectangular, inline and corner activity complications remain available; Plan Limits adds circular, rectangular and inline complications for the highest active percentage, and Requests adds a circular count from the last sync. Tapping a limits/request complication opens that screen. Packet revisions reject duplicate and out-of-order deliveries, including replies after an account reset. Offline refresh explains how to reconnect and preserves dated data. Large packets keep requests ahead of provider details and explain omitted providers. The Watch uses the light/dark/tinted Icon Composer asset and a validated opaque fallback PNG.

Requests on Watch query existing approved hosts on the signed-in account. Each detail shows the host, action, full bounded preview and expiry. Allow Once and Deny answer that request; Always Allow confirms the tool or safe command prefix remembered for that chat only. Long requests require iPhone review before allowing. The iPhone revalidates the exact live request, expiry, account and trusted host before sending any choice; it never automatically pairs a host or grants workspace access. Watch packets include up to twelve expiring previews, stored with file protection and excluded from backup. Widgets and complications display no request previews.

Watch requests can wake the companion iPhone app in the background when WatchConnectivity is reachable. The host must be running and accessible; unavailable replies never claim an approval succeeded. Agent notifications use the existing review route: tap to open the host's current pending request and choose Allow, Always Allow or Deny there. Push payloads carry only a fixed reason and machine identifier. Don't ask mode does not generate agent permission requests.

## Signing

Register `group.ai.tokenstat.tokenstat` and assign it to all four bundle IDs:

- `ai.tokenstat.tokenstat`
- `ai.tokenstat.tokenstat.widgets`
- `ai.tokenstat.tokenstat.watchkitapp`
- `ai.tokenstat.tokenstat.watchkitapp.widgets`

Regenerate provisioning profiles after changing assignments. The existing iOS archive script uses automatic signing and validates the app, widgets, Watch app and complications before upload. Simulator targets use ad hoc signing so App Intents execute without a developer team.

For Developer ID Mac builds, set `TOKENSTAT_MAC_PROFILE` and `TOKENSTAT_MAC_WIDGET_PROFILE` to authorized app/extension profiles. Release CI uses `DEVELOPER_ID_PROFILE_BASE64` and `DEVELOPER_ID_WIDGET_PROFILE_BASE64`. `scripts/sign-mac-app.py` validates App Group authorization and signs the extension before the app. Properly signed installations are required for shared-container behavior.

## Starting a chat

Repositories groups the folders registered on this computer and connected
hosts, including Git checkouts and ordinary folders. New chat opens a dedicated
composer with a repository picker. Add repository uses the existing folder
selection and registration flow. The normal composer provides attachments,
agent/model/effort, working style, permissions and supported fast mode. Draft
text, files and setup stay with their account and repository when switching.
Opening this screen, selecting files, choosing a repository, or canceling
folder selection does not create a conversation; Send hands the prompt and
files to the normal chat creation and delivery path. With an empty prompt,
Open chat creates the normal composer for image/file-first messages without
starting a model turn. Repository identifiers,
host requests and saved sidebar preferences retain their existing formats.

Send draws the interactive glass field into the tokenstat logo, whose three
bars refract the light while creation, attachment staging and
the first delivery prepare the retained conversation. Preloading uses up to
1.6 seconds from the send, with no minimum animation delay; slower deliveries
continue in the chat. Opening the prepared reader avoids a second fetch and
loading cover. Leaving during this handoff keeps the transferred draft and
any in-flight delivery with its conversation. Reduced motion, dim flashing
lights and reduced transparency use a still or solid prism.

## Simulator inspector (macOS)

Open **Simulator** from the chat workbench's tool picker. Select an available
iPhone or iPad and choose **Attach simulator**; a stopped device boots first.
The live display uses a native Metal view. Click, drag, scroll or type while
the screen is focused. Command-V transfers the Mac clipboard before pasting;
Command-C and Command-X copy selected device text back to the Mac. Device
controls include Home, lock, portrait and landscape, light/dark appearance,
Settings and a full-resolution PNG export. The device menu exposes hinge
postures for supported foldable iOS devices.

Fit restores the normal interactive screen. Zoom and the expanded viewer help
with larger devices. The cube opens a solid generic phone or tablet model with
rounded metal edges, glass, side buttons and rear cameras. Its screen stays live.
Drag in any direction for a full orbit, scroll to zoom, and double-click or press
Home to reset. Arrow keys also rotate. Motion settles when interaction ends and
respects Reduce Motion. Preferences store
pinned devices, a default and automatic following per repository and account.
Newly booted devices can open this tab while that repository's chat is active.
Hide, close and detach release the live display without shutting down the
device. Shutdown requires the explicit device action.

Install full Xcode and at least one iOS runtime, and select that installation
with `xcode-select` or `DEVELOPER_DIR`. Runtime display and input capabilities
are checked when attaching; an unsupported runtime reports an error and can
be opened externally. Restart tokenstat after switching Xcode installations.
No SDKs are downloaded and no device data is erased by the inspector.

When tools or devices are missing, the Simulator tab shows setup cards for iOS
and Android separately. They distinguish missing Xcode tools, missing iOS
runtimes/devices, missing Android SDK tools and missing virtual devices. Each
card explains where to finish setup, opens the installed development app or its
official download page, and links to the platform's setup guide. Refresh checks
again without restarting tokenstat. These status cards also stay available in
Simulator preferences when one platform already has working devices.

Android support uses an existing SDK found through `ANDROID_SDK_ROOT`,
`ANDROID_HOME` or the standard Mac SDK location. Install platform-tools, the
emulator and an AVD through your normal Android tooling. Phone and tablet AVDs
appear in the same picker. They boot without an extra window, stream their
screen through native video decoding and support tap/swipe, keyboard,
orientation, appearance, Settings, screenshots and explicit shutdown. Android
text input follows ADB's supported characters; holding the screen sends a long
press. Keep Android platform-tools current; connections are pinned so a reused
emulator port cannot redirect controls to another device. iOS clipboard transfer supports
Unicode. The inspector is local to this Mac and is not exposed by phone or
Windows clients or remote repositories.

Mac agents receive the current `TOKENSTAT_WORKSPACE_ID` and simulator
instructions. After building, installing and launching on a concrete device,
an agent can use the app-targeted macOS command described below with an
attachment URL, or include it as a link in its reply:

```text
tokenstat://simulator/attach?device=DEVICE_UUID&workspace=WORKSPACE_ID
tokenstat://simulator/attach?device=android%3AAVD_NAME&workspace=WORKSPACE_ID
```

URL-encode both query values. Attachments select only a registered local
repository in the current account and a concrete available device. Agents
still capture screenshots and test with the native SDK tools; attaching the
inspector does not itself prove the app works.

Run `scripts/run-swift-tests.sh` for inventory, link validation, geometry,
process cancellation and workbench regressions, and
`python3 scripts/check-simulator.py` for the production native boundary,
preferences, owner isolation and incremental video framing. These checks do
not boot devices. Live acceptance additionally covers phone/tablet input,
rotation, screenshots, hide/reopen, foldable panel switching and Android
stream cleanup against installed runtimes.

### Agent desktop actions

Agents running in tokenstat receive `TOKENSTAT_WORKSPACE_ID` and instructions
for opening the desktop UI when asked, including showing changes after a job.
The same navigation URLs work on macOS and Windows. They can be opened from a
terminal or included as clickable links in a reply:

```text
tokenstat://workbench/open?workspace=WORKSPACE_ID&tool=changes
tokenstat://workbench/open?workspace=WORKSPACE_ID&tool=inspector&tab=files
tokenstat://workbench/open?workspace=WORKSPACE_ID&tool=browser&url=ENCODED_HTTP_URL
tokenstat://workbench/open?workspace=WORKSPACE_ID&tool=terminal
tokenstat://workbench/open?workspace=WORKSPACE_ID&tool=terminal&session=SESSION_ID
tokenstat://workbench/open?workspace=WORKSPACE_ID&tool=terminal&new=1
```

Workspace IDs are the registered paths, with a remote prefix when applicable.
URL-encode the complete value. A query `+` represents a space. Encode a literal
plus as `%2B`. Local Mac chat turns also receive `TOKENSTAT_DESKTOP_APP`, the
sending application's bundle path. When it is nonempty, use
`open -a "$TOKENSTAT_DESKTOP_APP" "$url"` with the constructed URL in `url`.
This directs actions to the same app, including a local Debug build. Without
that value, `open 'URL'` uses the registered application. On Windows use
`Start-Process 'URL'` in PowerShell. `changes` shows the current working tree. Add
`commit=FULL_COMMIT_SHA` to show a committed result using its full 40- or
64-character hexadecimal id. Inspector tabs are `files`, `changes` and
`history`. A browser action with `url` opens directly in
the embedded browser, while ordinary HTTP links keep the user's destination
choice. Terminal actions show existing sessions, reveal an exact live project
session, or start a normal fresh shell with `new=1`. Links accept no command
text, and unknown projects or sessions are reported rather than guessed.
Requests are consumed once, including across navigation and cold launch.

## Chat inspector

Mac sidebar detail cards refresh while open, including context counts and
capacity, usage, native session IDs and repository changes. Terminal cards
observe their retained session directly, including its final usage after exit.
Unreported context stays unknown rather than appearing as zero percent.

Context and MCP details use the host's read-only `chat.inspection` response.
The combined statistics panel shows the latest reported prompt footprint,
fresh/cache breakdown when reported, and archive-wide conversation totals.
The usage bar includes fresh input, output, cache reads and cache writes.
The compact summary labels context tokens and capacity. A capacity reported
for the same resolved model remains available between turns and is identified
as a previous report; a missing capacity stays unknown.
A bounded history plots the latest 24 context changes for the selected agent
and model. Tools are grouped by source with searchable, bounded drilldowns;
connected/reported MCP servers appear first and other states start collapsed.
Disclosure rows are full-width buttons on every platform. Window sizes from the model catalog
are labeled; agents that do not report context remain unknown. Agent-reported
MCP states and tool inventories are distinct from entries found in that
backend's host/project configuration. Configuration alone does not establish
availability in a chat. Idle/previous-turn connections are labeled as reports,
and capped tool/server lists are marked partial. Snapshots are scoped to the selected backend, model and
turn, and saved transcript copies do not query live connections. Older hosts
keep chat working and show details as unavailable.

Chat activity has a compact summary above the composer and an expandable
Activity panel in the inspector/setup view on Mac, iPhone/iPad, Android and
Windows. It shows a reported goal, token/time budgets when supplied, plan
steps, and subagent tasks and status. `/goal`, `/plan` and `/subagents` open
those details locally; they do not create a goal, change its lifecycle, or
send a prompt. Reported plans also appear as checklists in the conversation,
showing completed, current and upcoming steps. The activity dialog opens
sections with content automatically; manually opening or closing a section
is preserved as reports refresh. Specific slash commands focus their requested
section. Only current, successfully refreshed run reports show live
subagent counts. Previous reports remain labeled, and an unreported section
is distinct from a reported empty list. Saved transcript copies do not fetch
live activity.

The host accepts these verified protocol signals. Availability depends on the
installed CLI and what it emits in this chat; a terminal slash command alone
does not establish a headless telemetry channel.

| Backend | Goal | Plan | Subagents |
| --- | --- | --- | --- |
| [Codex](https://learn.chatgpt.com/docs/app-server) | Persisted thread goal and budget | Turn plan updates | Collaboration items and child lifecycle |
| [Claude](https://code.claude.com/docs/en/agent-sdk/subagents) | Not reported | Successful TodoWrite and task updates | Native local-agent task lifecycle |
| [Cursor](https://cursor.com/docs/cli/reference/output-format) | Successful goal tool updates | Successful todo/plan tools | Task identity and reported foreground/background result |
| [Muse](https://dev.meta.ai/docs/muse-code/extending) | Native goal control records | Todo snapshots | Subagent control lifecycle |
| [Grok](https://docs.x.ai/build/cli/headless-scripting) | No verified headless goal record | ACP plan updates | ACP subagent lifecycle |
| [OpenCode](https://opencode.ai/docs/tools/) | Not reported | Successful todowrite | Child session/task metadata |
| [OpenCode 2](https://opencode.ai/docs/agents/) | Not reported | Only if a todo record is emitted | Task identity; lifecycle remains unknown when omitted |
| [Antigravity](https://www.antigravity.google/docs/cli/headless/) | No verified headless goal record | Not reported | Explicit child identity; lifecycle remains unknown when omitted |

Grok and Antigravity document `/goal` in their interactive interfaces, but
Tokenstat does not infer a live goal from assistant prose or a tool named
like a goal. Goal, plan and child state are bounded and stored with the chat's
backend/model/run ownership. A completed spawn tool does not by itself mean
that its child has finished.

The Mac, iPhone/iPad, Android and Windows composers offer `/compact`, `/status`,
`/context`, `/usage`, `/mcp`, `/tools`, `/goal`, `/plan`, `/subagents`, `/help`,
and `/stop`. Type `/` to filter
commands; selecting one fills the draft and Send executes it. On Mac/Windows,
arrow keys select, Enter completes or executes, and Escape closes the menu.
Read-only commands open the statistics panel without a model turn. Native
compaction needs an existing Claude or Codex session, an up-to-date CLI and
hostd, no attachments, and an idle chat. Codex uses `thread/compact/start`;
Claude receives its native `/compact` command. A dedicated `chat.compact` RPC
ensures older hosts refuse the operation instead of treating it as a prompt.
Unsupported agents/CLI versions
report a refusal instead of receiving a compaction prompt. Other agents retain
the same read-only commands and stop action. See [Claude SDK commands](https://code.claude.com/docs/en/agent-sdk/slash-commands)
and [Codex app-server](https://github.com/openai/codex/blob/main/codex-rs/app-server/README.md).

Automatic attachment downloads allow 5 MiB. Local images bypass that transfer
threshold and use downsampled previews that preserve transparency, including
file-backed originals.
Images share bounded galleries with proportional thumbnails on a quiet
background. One, two or three images share a row; larger sets use two paired
rows with an overflow count. The image viewer provides navigation, zoom, Open
and Save. Explicit image reads and structured tool-image results carry their
tool-call identity, so thumbnails appear beside that step, including collapsed
groups. Older or unmatched records remain ordinary galleries. Remote resource
URLs and paths mentioned in output do not authorize local file reads.
Images and files can be dropped across the chat pane, including the transcript
and its empty margins, through the same attachment path as the composer.
Screenshot thumbnails fall back to their image data if a temporary file URL
is unavailable.
Pull and Push dialogs are owned by the desktop window, so an inspector peek
can auto-hide while a review remains open.
On Mac, clicking the dimmed chat outside the image viewer closes it and consumes
the click. Viewer controls, other windows and nested dialogs keep it open.
The Mac viewer opens at a larger size. Enlarge viewer fills the available app
window, Restore viewer size returns to the usual size, and Reset zoom only
changes magnification. Escape closes the viewer.

Desktop chats have a resizable side workbench with Changes, Browser, Terminal
and Inspector tabs. A new workbench opens Inspector first, followed by the
requested tool, which becomes active. Closing Inspector keeps it closed while
other tools remain. The add menu opens or selects a tool. Hiding the workbench
retains its tabs, browser page and terminal sessions.
The open or hidden choice and selected tool follow chat navigation across projects,
while each project keeps its own content. The inspector shell stays mounted
across repository switches. Up to eight recent reports stay available for thirty
seconds while a fresh read runs; cached reports never claim live status and do
not cross login, account, backend, model or run changes. Divider dragging updates only the pane
layout and saves the width on release. A changed-files card opens that turn's
recorded patches, with the pressed file first and repeated edits in
order. Committing or editing again does not replace those patches. Missing
patches remain unavailable. Working tree switches to current Git changes, with
Commit and sync for the existing commit, pull and push controls. History commits
open in the same side review. Mobile navigation is unchanged.
Pull and Push detect Git LFS in the checkout and reviewed commits. Their setup
card asks before installing through an existing Homebrew installation or enabling
repository-local LFS; other hosts get the installation guide and a recheck action.
Git filters and hooks can find Homebrew tools even when the app starts from Finder.
Reviewed pushes upload their LFS objects before sending the Git ref, so custom
hooks can remain intact. Setup changes repository filters and leaves hooks alone.

## Verification

Run `scripts/run-swift-tests.sh` and `python3 scripts/tests/AppleWidgetSigningTests.py`. The ecosystem tests cover URL validation, midnight/timezone rollover, unavailable/locked data, snapshot persistence, source replacement and out-of-order Watch packets.

For isolated simulator UI checks without account/network data:

```sh
xcodegen generate --spec apps/mac/WidgetQA.yml
xcodebuild -project apps/mac/WidgetQA.xcodeproj -scheme Tokenstat \
  -configuration Debug -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath target/WidgetQA ARCHS=arm64 ONLY_ACTIVE_ARCH=YES
```

The fixture can seed typical, empty, offline and large-value/long-name snapshots and an inert approval request, refresh data and execute navigation/search/usage intents. Launch with `--render-widget-gallery` to export native SwiftUI layout PNGs into its Documents/widget-layouts directory for all card sizes, glass/black styles, accent tints and Lock Screen launcher layouts. The accented-mode fixture exercises adaptive layout but ImageRenderer does not apply the system compositor's tint/glass effects. These are layout checks; system widget rendering and interactions still need simulator/device checks. The fixture is excluded from shipping targets. Test system widget configuration, sizes, appearance, tint, links, controls and Watch sync on signed simulator installations. Spoken Siri, Apple Intelligence behavior, Lock Screen privacy and physical-device Handoff also require device/TestFlight verification.

## Device acceptance and release uploads

Use the following checks on the new TestFlight build with a signed-in account and a running, trusted computer:

1. **Live Activities:** enable Tokenstat's Live Activities in iPhone Settings. Start a longer conversation or terminal and open that exact session on the phone, then lock the phone or return Home. Check the Lock Screen and Dynamic Island while working, waiting for approval/input, done, failed, stopped and disconnected. Tap the activity to return to the exact chat or terminal. Test a run finishing while the phone is locked to verify the deployed APNs path. Reopen after an offline launch and confirm that an activity starts after reconnection. Activities start from a run observed by the foreground app; backend deployment alone does not remotely start an activity. The matching host must support protocol 31 or later for chats and 32 or later for terminals. Disabled activities must leave sessions usable. ActivityKit request failures appear under the `LiveActivities` category in the iPhone device console.
2. **Shortcuts and Siri:** open Shortcuts, add an action from Tokenstat, and run Open Screen, Open Project, Get Usage, Refresh, Search and Get Streak. Use a visited project so it appears in the account-scoped picker. Then try “Show my usage in tokenstat,” “Open tokenstat Workspaces,” and “What is my streak in tokenstat.” Usage announces its date/scope; it does not expose chat contents or execute agent commands. Confirm old project selections stop resolving after account changes. Apple Intelligence contextual actions depend on device/language support and require physical-device verification.
3. **Widgets and Watch:** select one provider, several, and all; compare Circles/Bars, 5-hour/Weekly/Both windows, chart-free totals, all supported sizes, Light/Dark/Glass/Black and system Clear/Tinted. Check expired/offline readings and sign-out. On Watch, switch Today/Week, refresh limits, and review an approval including expiry and Always Allow confirmation. Check the icon, complications, account changes, unreachable phone, large text and Reduce Motion.
4. **iPhone Duo:** compile with Xcode 27.1 RC or newer and test the app's existing responsive layouts in Duo's poses and orientations. SDK support does not replace device/Device Hub layout checks.

Apple accepts Xcode 27.1 RC / iOS 27.1 builds for App Store Connect and internal/external TestFlight, as listed in the [October 5 release notes](https://developer.apple.com/help/app-store-connect/release-notes/). Use `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer scripts/upload-ios-appstore.sh` with the local 27.1 installation. This archives, signs, exports, validates and uploads; it does not submit for App Review or change listing metadata. Commit a new build number before uploading. Device Siri, Apple Intelligence, physical APNs delivery and system glass composition are separate acceptance checks; native fixture renders cannot prove them.
