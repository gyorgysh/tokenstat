# Changelog

Every version of tokenstat: the CLI, desktop and mobile clients, host daemon,
and MCP server. They develop together under one version number. A stable
release carries every CLI target and the macOS desktop app. The Windows
desktop is a review build. Newest first.

## [1.31.0] - 2026-12-09

### Added

- On Mac, right-click a chat image to open it, copy it, save it, or reveal the original file in Finder.

### Fixed

- Short diffs in turn changes and diff previews start at the top instead of floating in the middle.
- On Mac, arrow keys move through the whole Chats list after you start a new chat, not just that project's chats.
- Replies that link to many project files no longer end with a false "up to 20 files" error.
- A plan an agent leaves open at the end of a reply updates the plan panel instead of showing as raw code.
- Sending files no longer fails with "invalid attachment directory" after a chat's files were opened in Finder.

## [1.30.0] - 2026-12-08

### Added

- Plan limits prefer `grok usage --json` for unified Grok Build accounts and fall back to stored credentials for older CLIs and legacy xAI accounts. When Cursor and Grok Build share a merged plan on the same account, Home shows that limit once under Grok instead of repeating it.
- Antigravity chats show subagents, step plans, context size, tool inventory, read images, and live file edit counts in the timeline and inspector.

### Changed

- Antigravity plan limits prefer `agy usage --json` on newer builds and fall back to `agy -p /usage --output-format json` on older ones.

### Fixed

- On Mac, Metal chat text stays in sRGB without flashing bright white during scrolling or redraws.
- Antigravity turns wait for running background tasks instead of cutting off after two minutes, hide daemon exit noise from replies, retire lingering child processes after a final result, and match hook approvals and tool outputs to the same step row.
- Finished chats clear Working before the final completion event arrives and recover cleanly if a turn lock fails. On Mac, switching away from a chat keeps refreshing running workspaces in the sidebar so completed chats do not stay marked Working.
- Antigravity plan limits ignore placeholder 1970 reset timestamps instead of showing a bogus reset date.

## [1.29.0] - 2026-12-08

### Added

- Agent setup detects legacy Cursor and Grok CLIs and offers an upgrade to the unified Grok Build CLI. Existing Cursor chats keep their transcript and native session ID. Switch the agent to Grok Build in Setup to continue with the saved context.

### Changed

- On Mac, chats in the sidebar are prepared after launch, so they open at once and without a loading placeholder.
- On Mac, switching chats leaves hidden workspace views on their last visible project. Sidebar warming and transcript loading do less work before the newest messages are visible.
- On Mac, Home and Insights reuse data as you switch between them. Local Insights shares an archive scan across reports.
- On Mac, charts show a cached preview while they load and reopen faster when you return to a chat.
- On iPhone and iPad, authorized terminals appear as soon as they load, even while the machine is still loading chats.

### Fixed

- On Apple platforms, SwiftTerm 1.99.5 improves input method handling and limits memory use during truecolor output.
- Updated Rust dependencies to address two JSON parsing advisories and replace a withdrawn crate version.
- Profile sync releases its lock when a sync ends, even if another process starts at the same time.
- On iPhone and iPad, older messages keep their place while a reply is streaming or more history loads.
- On iPhone and iPad, pulling to refresh a machine finishes while its page stays open.
- On Mac, a build with an identical bundled host daemon keeps the running daemon. Extra host connections close after a burst of requests.
- On iPhone and iPad, Cyber Week pricing only appears on eligible yearly subscriptions. On Android, offers with multiple introductory prices keep their regular offer details.
- Antigravity chats show when background tasks keep a turn open. A stalled wait ends with a retry message, and a final result clears Working even if the CLI lingers.
- Consecutive Codex messages keep their paragraph break when a reply starts with an empty update. A final update using the alternate content field no longer repeats text already shown.
- On Mac, a project with a long recent chat history leaves room for other projects’ sidebar previews.
- Compact Mac toolbar menus and VoiceOver keep section counts, and VoiceOver identifies the selected sidebar chat.
- Plans from Codex show as a plan card instead of raw code, including in older chats.
- On Mac, a long chat title in the sidebar fades out before the pull request and status marks instead of running under them, and scrolls into view when you hover, including after you resize the sidebar.

## [1.28.0] - 2026-11-29

### Added

- On Mac, Account shows your plan and where to manage it.
- On Mac, the chat inspector lists the chat's pull requests and the files it changed.
- On Mac, the attach button lets you pick images and videos, files, or what you copied.
- Plans show limited-time discounts on Android, iPhone and iPad, and until December 13 the Cyber Week price on yearly plans, with a reminder for Free and monthly members when they open the app and in Account.

### Changed

- Dot Waves no longer has floating white dots, and tool steps stay readable over either chat background.
- On Mac, sidebar notices close on their own after 10 seconds, and a computer that can't be reached shows an icon on its projects instead of a notice.

### Fixed

- On iPhone and iPad, the Yearly and Monthly switch in Plans responds to the first tap.
- tokenstat no longer opens a Google sign-in page in your browser on its own, which could happen right after your computer started.
- Your own chats load when you're offline or signed out.
- On Mac, moving between chats with the arrow keys shows each chat at once instead of a loading screen.
- On Mac, iPhone and iPad, turning a chat background on or off no longer reloads the chat.
- On Mac, iPhone and iPad, a chat that can't load offline keeps showing its saved messages instead of going blank.

## [1.27.0] - 2026-11-27

### Added

- Keep separate agent logins with profiles, such as Work and Personal, and pick one when you start a chat or open a terminal. Add profiles on Mac or Windows. Lock a repository to a profile so work code never runs on a personal plan. Plan limits and Insights split by profile. Claude, Codex, Grok, OpenCode and Muse keep a login per profile, while Cursor and Antigravity use this machine's login.
- Routing asks whether a setting is for all your chats or only this one, and chats on the default now follow it when you change it. Mac, iPhone and iPad walk you through it step by step, and on Mac you can set the default in Account → Routing. Update the computer to 1.27.0 for chats to follow the default.
- Run chats, tasks and automations on local models from LM Studio or Ollama, with Claude, Codex or OpenCode. Claude needs a server with the Anthropic Messages API. iPhone, iPad, Android and Windows can now start terminal agents on a local model too.
- Claim your tokenstat.ai handle in Account on any client, and choose whether your profile is public and listed by search engines.
- When an agent has a newer version, chats offer Update and send, or Skip this version. On Mac, Refresh in the agent picker checks every agent, and setup can update them all at once.
- On Mac, iPhone and iPad, give your chats an animated dot background, Dot Waves or the quieter Dot Code, from the chat's More menu or Appearance. It follows your colour theme in Light, Dark and OLED.
- On Mac, click your name on Home to open your profile.
- OpenCode Go limits come from OpenCode's own login, with a stored API key as the fallback.

### Fixed

- Local model usage shows as Local and costs nothing, in the apps and on your synced profile. Local chats hide cloud plan limits and help you recover if the model server stops, and the picker warns when a model has less than 64K of context.
- On Mac, iPhone, iPad and Android, drafts, pins and recent places stay with your account when you claim or change your handle.
- On iPhone and iPad, chat lists show the pull request a chat opened.

## [1.26.0] - 2026-11-25

### Added

- Chats show the pull requests they opened or mentioned: green when open, purple when merged, red when closed, with a count when there are several. Older chats and every repository you have added are covered. Find the mark on the chat on Mac, Windows and Android, or in the chat menu on iPhone and iPad. Opening one asks whether to view it in tokenstat or in the browser. Tick Remember my choice to stop being asked, and change it later in Account → GitHub pull requests on desktop or Account → This device on phones and tablets. Update the computer to 1.26.0 to see more than the branch's own.
- On Windows and Android, Keep offline saves a conversation's text on this device. Search finds those copies under Saved work on Windows and in Search on Android.
- On Android and Windows, choose Auto, Light, Dark or OLED and a color theme under Appearance, in Account → This device on Android and Account → This PC on Windows.
- On Android and Windows, Pull and Push can help you enable Git LFS on the connected computer before transferring large files.
- On Android, Rate tokenstat in Legal opens a sheet where you can rate on Google Play, send feedback, or stop the automatic ask. After you rate or send feedback, tokenstat no longer asks on its own.
- On Android, Continue on another device in the chat menu shares your place, and your unsent text and attachments if you choose. A chat shared from another device offers to continue from it.
- On Android, SSH lists the servers you trust. Forget one to be asked again on the next connection.
- On Android, paste images from the keyboard or clipboard into either chat composer to attach them.
- On Windows, paste a screenshot or copied file into a chat composer with Ctrl+V to attach it.
- On Windows, the chat list’s More menu can delete a project’s private chats after you confirm. Their local drafts and queued messages are removed too.
- On Windows, choose where web links from chat open. Open them beside the chat in tokenstat or in your browser, and change the default in Account → This PC.
- On Windows, create a folder on the selected computer while adding a remote project.
- On Windows, enter a paired computer’s approval code from Devices to open its projects.
- On Windows, request viewing or control access when a paired computer blocks the screen viewer.
- On Windows, import, replace, and remove custom theme files under Account → This PC → Appearance.
- On Windows, see each computer’s usage at API list prices in Account → Devices.
- On Windows, reorder saved SSH hosts by dragging or using Move up and Move down in the host menu.
- On Windows, create, edit, and set a project’s default persona from chat setup.
- On Windows, Changes can start Auto commit with the agent and model you choose, and check the result if the start response is lost.
- Windows can import DigitalOcean Droplets and AWS EC2 instances as SSH servers.
- Windows Screen can play or mute sound from the paired computer.
- Both Windows chat composers can insert text from an installed Windows speech recognizer.
- On Windows, Continue on another device shares your reading position and can include your unsent draft and attachments.
- On Windows, the new chat page shows the selected repository’s branch, seven days of usage at API list prices, and agent plan limits.
- On Windows, the focused screen viewer shares text copied on either computer while you control the remote screen.
- On Windows, send a file to the connected computer from the screen viewer while control is enabled.
- On Windows, change the SSH vault password, reset it with a recovery code, or replace the recovery code.
- On iPhone and iPad, empty-state and onboarding art no longer leave endless animations running after the screen is left.

### Changed

- Android chats open with much more history and load earlier messages on their own as you scroll back, keeping the line you were reading in place. How much history a page holds follows the phone, so older and entry-level phones load smaller pages.
- On Windows, chats open with more history, load earlier messages on their own as you scroll back, and keep the line you were reading in place.
- On Windows, new words in a streaming reply fade in while you follow the chat. Turn it off under Chat detail. Windows animation settings also apply.
- On Mac, All repositories shows what each repository needs next: a chat waiting for you, failed checks, a review request, a pull request ready to merge, files not committed, or commits not pushed. Cards show 14 days of tokens with the days pull requests were opened, recent chats, and counts that open the page they count. Repositories you have not used lately shrink to one line. Press Space or Peek on a card to see its changed files, pull requests and which agents worked there, and use the arrow keys to move between cards. Tokens and pull requests are shown for repositories on this Mac.
- On Mac, Changes in a pull request shows the file list beside the diff. Files, Git, History and the pull request tabs stay ready once opened, so switching back is immediate, and they show the shape of what is loading instead of a spinner.
- On Mac, the pull request header uses the same small controls as the rest of the app, with Open on GitHub beside Refresh.
- Antigravity plan limits still prefer the running app. When it is closed, tokenstat runs `agy -p /usage --output-format json` and maps the same group windows `/usage` shows, so agy keeps the login.
- Muse subscription limits prefer `muse usage --json` (Everyday and weekly windows) so Muse itself reads the login. The older account endpoint stays as a fallback when the CLI is missing.

### Fixed

- On Mac, opening Changes on a large pull request no longer freezes the app.
- On Mac, loading placeholders no longer leave a hidden animation running that slowed the app until it was restarted.
- On Windows, opening Changes on a large pull request no longer draws every line at once. A file list sits beside the diff.
- On Android and Windows, unsent chat text survives closing the app.
- On Android, sheet status and navigation icons follow the appearance selected in tokenstat.

## [1.25.0] - 2026-11-24

### Changed

- Chats open with more history and load larger pages as you scroll back, so long conversations need fewer pauses to fill in. A phone or tablet gets the larger pages once the computer it connects to runs 1.25.0.
- On iPhone and iPad, Rate tokenstat in Legal opens a sheet where you can rate on the App Store, send feedback, or stop the automatic ask. After you rate or send feedback, tokenstat no longer asks on its own.

### Fixed

- On Mac, the first scroll up from the latest message no longer jumps or stalls after you open a chat or a reply finishes.
- On Mac, earlier messages load again after you switch to another chat and come back. Before, scrolling to the top and pressing Earlier messages did nothing until the app restarted.
- On Mac, loading earlier messages keeps the line you were reading where it was, with the older messages appearing above it. Before, it could land on the top of what just arrived and keep loading page after page.
- Scrolling back through chats full of tool steps, plans and pictures no longer jumps as older rows come into view, and the text stays still when you come back to a chat you had read far back in.
- On Mac, the scrollbar keeps a steady size and place while you read back through a long chat, because older messages are now laid out at their real height.
- On iPhone and iPad, a slow drag up just after opening a chat now moves the conversation. Before, it barely followed the finger and sprang back to the latest message on release.
- Scrolling while a long reply streams is smoother. Finished parts of the reply are no longer redrawn on every new word, and the reply refreshes about once a second while you read elsewhere.
- Long numbered lists no longer show a stray blank line partway through.
- Antigravity plan limits show again with Antigravity 2.34 and later. tokenstat reads the 5-hour and weekly limits for each model group from the running app, the same ones the app shows. A spent limit now reads as used up instead of missing.
- When the Antigravity app is open but its language server does not answer, tokenstat says so instead of reporting that the app is not running.
- tokenstat reads the Antigravity sign-in that newer versions keep in the keychain, and skips an expired one instead of failing with an authorization error.
- When the Antigravity CLI runs out of quota in a chat, the chat shows the CLI's message and when the limit resets, instead of a generic exit code.

## [1.24.1] - 2026-11-21

### Fixed

- On Mac, scrolling up from the latest message with a trackpad no longer stalls. The first wheel movement stops following the end, so the transcript does not jump back while you scroll.

### Added

- On iPhone and iPad, Legal includes Rate tokenstat. It opens the App Store page where you leave a rating. The in-app rating sheet still waits two weeks between automatic asks.

## [1.24.0] - 2026-11-21

### Fixed

- Reading back through a long chat keeps your place. Earlier messages load above what you are reading instead of jumping you to the top of what just arrived, including inside long replies, and older messages keep loading on their own on Mac, iPhone and iPad.
- Scrolling back while a reply streams is smoother. The working indicator rests while you read elsewhere, and the newest words stop fading in until you return.
- Scrolling past very long replies has fewer long stalls on macOS 15 and later. The app draws the visible lines while keeping the full reply layout.

- Codex chats follow your Codex setup on every turn. A Codex update now reaches existing chats' model lists, and chats use your `config.toml` defaults, MCP servers, `AGENTS.md`, skills and rules. Plugins, notify scripts and project trust stay with your own Codex, and the approval gate stays on.

## [1.23.0] - 2026-11-20

### Added

- Choose No repository when starting a chat. These chats use one working folder on the selected computer and appear under No repository in the chat list. Update the computer to 1.23.0 to use this from a phone or tablet.
- On iPhone and iPad, choose Auto, Light, Dark or OLED and a color theme under This device in Account.
- A short setup tour on Home walks you through appearance and remote access. On Mac, it also covers the always-on host and plan limit sharing. Skip it or reopen it from Appearance.
- The Mac new chat page shows the selected repository’s branch and changes, seven days of spend, and the agent’s plan limits where available.
- Home on Mac shows a Finish setting up checklist for signing in, turning on remote access and linking another device. Hide it whenever you like.

### Changed

- On iPhone, tap the back button or swipe in from the left edge to return to the chat list. Tap the chat title to switch to a recent chat in the same folder or start a new one.
- The tokenstat logo keeps its colors in the Default theme and turns monochrome in Ink, Ember and Aurora. Plan badges follow the selected theme.

### Improved

- On Mac, the chat inspector uses thin separators and a small dot for context status.
- OLED keeps the Mac glass sidebar close to black and gives cards a faint edge. The activity calendar follows the selected theme and keeps quiet days visible in OLED.

## [1.22.0] - 2026-11-20

### Added

- On Mac, choose Auto, Light, Dark or OLED in Appearance. Pick Default, Ink, Ember or Aurora, or copy a prompt for your agent and import the theme it makes.
- The Mac sidebar starts with Glass and highlights on at 95% opacity. Your saved settings carry over.

### Improved

- On iPhone, a swipe from the left edge or a tap on the chat menu button opens the current repository’s chats and shortcuts to the app’s other sections. The chat title and repository sit together at the top.
- The Pick up where you left off card on iPhone, iPad and Android shows the repository. It reads “just now” for the first minute.
- Loading placeholders for chats and lists fill the available space on Mac, iPhone, iPad, Android and Windows.
- Refresh in the agent picker now reloads agents, models and limits together.

### Fixed

- On Mac, chat text stays in place when you scroll back to read during a long reply. Scrolling past the newest message no longer bounces the transcript upward.
- Unlocking an iPhone or iPad returns you to the open chat at your reading position.
- Chats started with the new chat button appear in their repository’s chat list right away.

## [1.21.0] - 2026-11-19

### Changed

- Handoffs between agents show as a banner with the new agent's name and what it was told. Windows shows handoffs for the first time.
- Find Pin and Continue on another device in the chat toolbar on Mac and at the top of the chat menu on iPhone and iPad. On Android, Pin appears at the top of the chat menu.

### Improved

- On Mac, the sidebar, toolbar and inspector header share one Liquid Glass surface. Adjust its opacity or turn off the sheen in Glass highlights.
- On Mac, rows, cards and buttons respond to hover and clicks, and chat controls animate when they change. Reduce Motion turns this off.
- The composer is shorter and chat titles use more of the toolbar.
- Chat characters have bigger eyes that look around, blink, wink and change expression.
- In All devices on Mac, the Models and Coding tools charts put each name and token total above its bar.
- Plan Limits shows the separate weekly Gemini 4 Argon allowance when Antigravity reports it on a Pro plan.

### Fixed

- Mac chats open at the latest message. Scrolling down past it keeps the transcript in place.
- The changes and pull request strip stays visible while it refreshes.
- A long chat no longer goes blank after opening it, returning to the app, showing the keyboard on iPhone and iPad, or resizing on Mac.
- A chat with a failed turn no longer keeps the computer busy while open.
- On Mac, dragging the sidebar or inspector edge follows the pointer, and the inspector can't be dragged out of the window.
- Previous and Next Conversation follow the sidebar order across folders.
- Jump to latest appears when a chat reopens where you were reading.
- On iPhone and iPad, a repository's chat list shows chats started elsewhere without a pull to refresh.

## [1.20.0] - 2026-11-14

### Improved

- The current plan step spins while the agent is working on it.
- A note for Muse during a turn can be cancelled or sent when the turn finishes, and a second message waits in the queue instead of replacing that note.

### Fixed

- Plan and question blocks written mid-sentence, or with the closing ticks on the same line as the JSON, no longer leave raw JSON in the chat.
- Muse mid-turn notes park and deliver after the turn ends. Stopping the turn keeps the note.

## [1.19.0] - 2026-11-13

### Improved

- Agent updates are noticed sooner. tokenstat checks soon after an app starts and about every six hours after, at most once an hour however often an app connects. If a vendor cannot be reached, the last known version stays marked.

### Fixed

- On Android, tapping a computer on Home opens its device page.
- On Android, following a long reply reaches its end when a turn finishes.
- On small Android screens, the composer keeps its model and controls on one row when space allows.
- On Android 15 and later, widget setup stays clear of the system bars and display cutouts.
- A Mac chat can recover while following if its scroll position moves below all its messages.

## [1.18.0] - 2026-11-13

### Added

- Dictate a message on Mac, iPhone, iPad and Android. Press the mic in the composer and talk, and your words appear in the draft as you speak. Switch languages from the recording bar or the mic's menu (long-press the mic on Android). Recognition runs on your device when your language supports it.

### Improved

- Codex keeps working on a goal until it is done. Ask it to keep going until something is finished, and it runs turn after turn until the goal is complete, paused or blocked. The goal and its status show in the chat's activity panel.
- Every agent keeps a plan for longer tasks, and it looks the same whichever agent writes it. Plans from Cursor, Antigravity, Grok, OpenCode and Muse show as the same checklist as Codex and Claude, without an extra "Updated the list" row.
- Paid plans include more relayed traffic: 5 GiB, 20 GiB and 40 GiB per rolling 30 days, up from 1, 5 and 20 GiB. Direct connections stay unlimited.
- You can send a text message while a file is still uploading.
- Automation transcripts show each tool as a compact row, on Android too.
- The Android composer matches the iPhone's. The agent chip shows the model and effort, setup, limits, Stop and expand share one row, and Send appears once there is something to send. The agent picker shows each agent's mark, limits and update button, on the new chat page too.
- On Android, failed steps in Minimal and Compact chat detail fold like any other step, and the line shows Failed or how many failed.

### Fixed

- View screen is back on iPhone, iPad and Android for Apple Silicon Macs. It now shows for every computer running the tokenstat desktop app, and no longer for servers that run only the CLI.
- A cancelled or unanswered send stays tracked until tokenstat knows whether it arrived, so a retry can no longer post the same message twice.
- Reopening a chat keeps the current messages on screen until the new ones load.
- Auto-commit uses the instructions you saved last, even when a job starts while you are editing them.
- On Android, the selected tab's highlight no longer cuts off a long label such as Repositories.

## [1.17.0] - 2026-11-12

### Added

- Messaging a long Claude chat after its cache has expired now asks first. It shows how long the chat was idle and how big it is, and offers to send your message to a new chat that starts small and can look things up in the old one.
- Switching models in a long, recently used Claude chat now asks first, because your next message makes Claude read the whole conversation again.
- tokenstat checks agent releases once a day. A dot on the composer button marks when the chat's agent has an update, and the picker offers an update button for each agent that is behind. The setup screen shows installed versions and can check on demand. A notice shows the update's progress and result, and updates made outside tokenstat clear the mark too.
- Cursor usage shows again for accounts whose usage history stopped listing it, such as accounts linked to an X subscription. tokenstat fills those gaps from Cursor's hourly totals and never counts the same usage twice.

### Improved

- Codex limits are current even when you have not used Codex since a window reset. tokenstat asks Codex for them directly, and falls back to its session logs, now including the ones from Codex chats run in tokenstat.
- A commit opened from Git history, in the inspector or in a Changes tab, now uses the same file list and diff as the Git tab. It opens on all files, lets you pick one, and can fold the commit message away.

### Fixed

- Claude chats can continue when Claude Code has deleted their old session. tokenstat starts a fresh session with a handover from the conversation.
- On Windows, a message sent to a new continuation chat stays available to retry if the host refuses it.

## [1.16.0] - 2026-11-12

### Added

- See Oh My Pi token usage and launch or install it from a terminal session.

### Improved

- Plans show as a checklist in the chat. Each update moves the checklist to where it happened, so it stays near the latest messages and old copies do not pile up.
- Long command output opens in a scrollable panel instead of filling the chat.
- Commit avatars in repository history no longer reload each time you reopen the inspector.
- The inspector's repository tab is now called Git. It shows one file at a time, with a file list beside the diff on wide screens that you can drag to resize, and a file picker in narrow panes.
- Review on a turn's changes card opens the edits that turn made. Later edits and commits do not change them, and a file edited more than once shows each edit.
- The agent picker shows each agent's 5-hour and weekly limits beside its name.
- Starred servers stay in the sidebar on Mac and Windows, so you can connect to one in a click.

### Fixed

- Codex limits include recently resumed sessions and show when a reading is stale, including after a plan change.
- Cursor usage can be refreshed after a failed fetch and accepts more recent usage records. It keeps arriving now that Cursor encrypts its saved sign-in.

## [1.15.1] - 2026-11-11

### Improved

- Busy chats show clearer activity indicators, with changing status phrases while an agent works.

### Fixed

- Answers to question cards reach a running Codex or Claude turn when live steering is available.
- The Mac sidebar keeps repository controls and headings readable in narrow windows.
- The local helper warning clears when the helper answers again.
- Plan updates reach the Plan panel even when text follows a closing code fence. Reply text after a question or plan block stays in the chat.
- Codex usage limits now match your current plan, so an older Pro reading no longer hides Plus limits.

## [1.15.0] - 2026-11-11

### Improved

- The chat agent picker guides you through choosing an agent, model and effort. You can search each list or go back to change a choice.
- On Windows, the new chat page puts the repository, message and agent settings together. Choose a folder on this computer or a connected one, and write a message or attach files before opening the chat.
- On iPhone and iPad, chat controls stay visible while you scroll or follow live replies. Tap Hide controls in the top bar or swipe up on the chat tabs for more reading space. Swipe down from the top or tap the labeled Show controls button to bring them back. Jumping to the latest reply keeps your choice. Pin to Home is in the chat menu.
- Swipe from the leading edge to go back from a chat even when its controls are hidden.
- The sidebar on Mac and Windows can list chats instead of repositories, grouped under Today, Yesterday, the past week's dates and Older, 30 at a time with Show more. Each chat shows its folder. A switch in the section heading picks the view, a filter opens from the same heading, and repositories can be sorted by hand, name or recent activity. In the chat list, the + button starts a new chat in any repository or adds a repository.
- Sidebar rows and buttons on the Mac are larger and easier to hit with a pointer or a touch screen.
- In Minimal and Compact chat detail, a failed step folds like any other step instead of taking a red card, and its line shows Failed or how many failed. On the Mac, step lines also highlight on hover.
- Claude plan limits now come from Claude Code itself, so they stay current after Claude Code renews its login, and each model's weekly window is shown. An optional live feed in Account > Plan limits reads them from Claude Code's status line. It keeps your own status line running and restores it when you turn the feed off.

### Fixed

- Codex, Claude Code and Muse chats show their plan in the Plan panel again, updated as they work, instead of writing it as chat messages. OpenCode is asked to keep its plan there too. Codex now asks questions as question cards instead of through a prompt the app could not show.
- Chats running in another repository no longer keep showing Working in the Mac sidebar after they finish.
- Android keeps the message field above the keyboard, including on small phones in landscape.
- Menus on the Mac no longer close by themselves, and selecting text no longer drops the selection, while an agent or a build is writing files in one of your repositories.
- Cursor plan limits are current again with Cursor 3.27, which encrypts its saved sign-in. If Keychain blocks access to it, Account and Home offer to allow access instead of saying no session was found.

## [1.14.0] - 2026-11-07

### Improved

- Chats with OpenCode 2 show reply text and reasoning as it arrives. Tool activity appears when a call starts, and usage includes the final step. Older OpenCode versions keep working.
- You can send updated instructions during an OpenCode 2 turn when the installed engine supports steering.
- Compact model pickers show the selected effort beside the model, with the agent identified by its icon.
- Minimal chat view shows a short preview of current reasoning and combines step-by-step token counts into one total for the turn.
- Images inspected by OpenCode tools appear as thumbnails beside the activity, including on connected devices.

### Fixed

- Permission requests stay in the conversation on Mac, iPhone and iPad, with the composer still available. Allow once approves one request; Always allow explains which tool or command is remembered for the chat. Buttons wrap when space is tight.
- Always allow saves its rule before the tool resumes. Commands that cannot be remembered no longer offer that choice.
- New chats consistently start in Don't ask, including after an Ask first conversation. Unsent drafts and existing chats keep their permissions.
- A visible Mac chat keeps mobile attention notifications quiet even while another app has focus. Queued alerts are checked again before delivery.
- Stopping a chat clears unanswered permission requests. The next message no longer fails with a false “already running in another instance” error.
- Tool results stay with their original turn and activity, including Cursor calls and results that arrive late.

## [1.13.0] - 2026-11-06

### Improved

- Account settings on iOS and Android show the installed version and build number.
- Chat setup on iOS and Android groups the agent, model, working style and permissions into sections with explanations. Extra settings stay out of the phone composer.
- Compact composers show the agent icon and model on one line, with full agent and effort choices in the picker. Android moves its actions to another row when space is tight or text is larger.
- Desktop composers keep the model picker in reach and put working style and permissions in Setup. On Mac, the usage ring opens a preview with a link to full details, and sidebar resize handles match the tool pane.
- Chat tabs on iOS share the available width, follow the reading direction, and scroll when labels need more room. Repository and recent-chat lists use consistent row spacing and dividers.
- Streaming replies and switching between long chats use less processing on Mac, iPhone and iPad.
- Diff previews in iPhone and iPad chats follow the text size setting and fit the available width.
- Chat stays responsive while preparing larger attachments on Mac, iPhone and iPad.
- Terminals on Mac, iPhone and iPad use less CPU and memory when processing text and scrolling.
- Remote terminals display new output with less delay.
- Team online status uses fewer requests while the app is open and stops repeating updates while it is hidden. Accounts with no teams skip foreground status requests.
- On iPhone and iPad, images slide between pages in the viewer, with zoomed images keeping their own pan gestures. Zoom stays responsive after using Next or Previous.

### Fixed

- The Mac chat “Drop to attach” overlay clears after a drop or canceled drag, including when the message field accepts it. Escape dismisses a stale overlay before stopping a turn.
- On iPhone and iPad, swipe-delete confirmation points to the selected chat. Deleted chats also disappear from project lists.
- The Android usage preview stays in place as usage readings refresh.
- Floating tool panes on Mac stay within the chat area when the sidebar is open.
- Long replies, lists and code blocks stay visible, including after changing text size. Very long code lines wrap within the chat. Fixed an iOS crash while streaming long replies.
- Checking available paste actions on iOS no longer reads copied content in the background.
- New chat on iOS keeps the composer visible while a computer connects.
- Old built-in instructions are removed from starter personas even if they were saved again. Custom instructions and existing conversations keep theirs.
- Mac update checks compare against the running app, and installation rejects an older version than the one already installed.
- Edited files no longer trigger a false size error when attached.
- Mac file cards discard pending Open actions when their content changes.
- Closing “Continue on another device” cancels draft preparation and uploads it no longer needs. Original files remain available for retry.
- Chat captures the final output from agents that exit quickly on Mac, including short replies and error messages.
- Codex can edit files in the current project after you approve the tool request in Ask first mode.
- Remote terminals on iOS and Android keep final output across command exit and brief connection loss. On Mac and Linux hosts, reading continues while child processes still have output to send.
- Connected terminals use fewer status requests with updated computers. Android shows when commands finish and discards late replies from closed terminals.
- Android asks for notification permission when you turn on “Notify this device”. Declining no longer brings the prompt back when you rotate or reopen the app. If Android blocks notifications, the setting explains how to allow them.

## [1.12.0] - 2026-11-06

### Added

- Use `/usage` in chat to see the current agent's available limits, context usage, token counts and reported cost. The phone composer's usage ring shows the five-hour limit when available, then the weekly limit.

### Improved

- New words can fade in as replies arrive, including expanded reasoning, on supported Apple devices and Android. Smooth streaming is optional, respects Reduced Motion and adds no delivery delay. Long replies, tool output and busy terminal sessions reach connected devices with less delay, and long conversations take less work to read and display.
- A live timer below the latest response shows how long the turn has been running. It stays visible with smooth streaming off.
- Phone composers keep the model picker visible and give expanded drafts a full-width text field. Tap the usage ring for a quick preview, with full details one tap away.
- Chat attachments support files up to 250 MiB. Large images can load on connected devices, and local images appear without a download-size prompt. Large pasted images on Apple devices stay available in saved drafts.
- Before a transfer uses relay, Apple and Android clients explain the connection and show the available allowance when known. Direct transfers need no relay confirmation, and retrying a completed transfer reuses the saved bytes.
- Image viewers keep the point under your fingers when zooming, let you pan a zoomed image, and let you swipe between images at fitted size.
- Charts and 3D previews avoid repeated loading when their content has not changed and release their rendering resources when closed.
- New chats use the agent's own instructions by default. Untouched starter personas lose the old built-in brief; custom instructions and existing conversations keep theirs.

### Fixed

- Connected chat usage views read limits from the chat host, avoiding the extra wait for account sync.
- Background usage checks skip Keychain items that need permission and mark previous readings stale. On Mac, a dismissible notice lets you allow access now or do it later in Account → Plan limits. Each permission request reads one saved item and verifies that access is remembered.
- Saving offline chats on Apple devices no longer waits for Keychain on the UI thread, which could freeze the conversation.
- Long private chats no longer discard earlier messages at the old transcript size limit. Clients recover interrupted history reads and keep independent reading positions when the same chat is open on several devices.
- On Apple devices, following a long reply reaches its end, and opening a search result reveals its message inside a folded group of steps.
- Chat and terminal agents can run alongside other agents or Git operations in the same checkout without the “checkout is in use” pause.
- Stopping a Claude or Codex turn remains responsive when input or output backs up. Steering reports acceptance after delivery, and failed turns include the agent's error output.
- Shared drafts cannot replace local files still being added. Closing the handoff sheet or changing the draft stops an obsolete import.
- Android terminals and the in-app browser reject late updates from closed or replaced views. A preview or terminal renderer crash shows a recoverable error without closing the rest of the app.
- Direct-only connections retry sooner after a brief interruption. Windows approval buttons also reject stale replies after switching chats.
- Windows direct connections handle large transfers in both directions without resetting the connection.
- Refreshing a Windows chat keeps unsent drafts, and sidebar actions stay visible while they have keyboard focus.

## [1.11.0] - 2026-11-04

### Improved

- The agent, model and effort picker shows one tab per setting with its current value, so the model and effort lists are visible without scrolling past the agents. Typing searches every tab at once.
- The direct connection to your computers now asks the router over PCP, NAT-PMP and UPnP, re-checks the route every half minute, and survives router reboots and address changes. It also listens on IPv6 and opens the IPv6 firewall where the router allows it, so a phone on a cellular network reaches home directly more often.
- Moving the pointer across an empty new chat stirs a few dots into code, and a click on the empty page sends a ring of code outward. Still and silent with Reduce Motion on.

### Fixed

- A second computer no longer loses its direct connection when the router only maps the port number it is given: the listener moves to a free port instead of fighting over 7878.
- A VPN no longer sends the router mapping to an address the router cannot reach. The mapping uses the address on the interface that reaches the router.

## [1.10.0] - 2026-11-02

### Improved

- Apple terminals use the newer SwiftTerm engine and Metal rendering when available, while preserving the app's keyboard shortcuts, scrollback reading position and independent terminal sessions.

### Fixed

- The relay preference switch uses the app accent color on iPhone and iPad.
- Dragging a 3D model in chat turns the model on iPhone, iPad and Android instead of scrolling the conversation.
- Asking a computer for access shows the waiting card right under your computers, above Work by computer, on iPhone, iPad and Android.

## [1.9.0] - 2026-11-01

### Added

- Work with several computers at once on Mac, Windows, iPhone, iPad and Android. Repositories, chats and terminal sessions stay grouped under their computer. Approved computers can reconnect independently, and unavailable work is marked until it refreshes.
- Choose the computer and repository when starting a chat, including a remote working folder. Mobile repository views group work by computer and keep your chosen section order. A waiting connection offers an approval-code entry without a trip through Devices.
- Set a device to use direct connections only for remote work, without disabling account sync. Connection labels distinguish Direct from Relay; compact computer status includes power and CPU information when available.
- Preview supported 3D model attachments in chat on Apple devices, Android and Windows. The bundled viewer works offline, lets you orbit, zoom and reset the model, and keeps the original file available to download. Windows model viewing remains a review feature.
- Set up a headless Linux computer from the Mac or Windows client, with SSH and approval guidance in the connection flow.

### Improved

- iPhone and iPad Home can return directly to the latest conversation in a repository. Repository chats are easier to switch, with a persistent list on wider layouts and a conversation picker on a compact iPhone.
- On an open iPhone Duo or iPad, chat can sit beside a resizable browser, changed-file review or terminal. The Changes pane opens file diffs beside the conversation; Terminal can reattach a running repository session or start a chosen installed tool.
- Pull requests have paged lists, clearer status and people filters, richer review details and visible partial check results. Previously loaded data stays available during a refresh or connection failure; long descriptions open with Read more.
- Android Home, chat setup, repository browsing and pull request controls are closer to their iPhone counterparts. New chat remembers an eligible computer, and computer and repository pickers stay usable on narrow screens.
- Home keeps Continue focused on the latest project and conversation. Chat, pull request and Mac workbench controls have larger touch targets, and the Duo split divider responds more smoothly while resizing.
- Git Pull shows the reviewed commit count and an elapsed working state for large repositories and Git LFS transfers. Repository summaries keep useful added and removed line totals, using a changed-item count when Git has no line totals to report.

### Fixed

- Claude and Codex can run in separate interactive terminal sessions in the same checkout without closing one another.
- Closing a new chat returns to the repository chat list that opened it. Repository navigation also returns to the section and computer you came from.
- Switching chats on an open iPhone Duo no longer pulls the global sidebar over the conversation.
- Pull request, chat and multi-computer refreshes cannot apply late results from another account, a disconnected computer or an older selection.
- Large Git Pull reviews no longer stop at the ordinary one-minute request timeout. The Mac opens its own repositories before slower remote computer lists arrive.

### Security

- Updated SSH dependencies to address reported security alerts.

## [1.8.0] - 2026-10-28

### Added

- Interactive charts in agent replies on Mac, Windows, iPhone, iPad and Android. Point, tap or use the keyboard to read values, zoom in, open the data as a table, and export as PNG, SVG, CSV or JSON. Charts follow your theme, number format and reduced motion setting, and draw offline.
- Agents can make charts through the MCP server, the new `tokenstat chart` command, or the JavaScript and Python helpers. A chart is plain data in the conversation, so it still works after a chat is reopened, on another device, or with another agent.
- Teams, as an early preview. Share a repository checkout and selected chat history with people in your organization, then read and comment on shared chats from Mac, iPhone, iPad, Windows and Android. Teammates can ask your agent to work in a shared project once you allow it on your computer: off by default, ask each time with Allow once, Always allow or Deny, or automatic. Stop sharing a project at any time and it stays on your computer with its chats and history. Creating an organization needs Elite, and members need Pro or Elite.

### Changed

- Plans have new names: Supporter is now Plus, Patron is now Pro, and Legend is now Elite. Prices, features and existing subscriptions stay the same.
- Paid plans no longer start with a free trial. The free plan, with two devices and remote access within a relay allowance, is the way to try tokenstat.
- Remote access is now included on the free plan. Paid plans add more devices, longer history and more relay traffic.
- The new chat page shows what to do first when there is no repository or computer yet, instead of a composer that cannot send.

### Fixed

- Routing now moves to the next agent when Claude reports a session or weekly limit, and continues on Claude after the limit resets. It used to treat that message as a plain failure and stop.
- An agent turn, or a Git or editor action, now says when its checkout is already in use, including through a linked checkout. Separate clones can still run side by side.
- Terminal status follows the process. Closing the output no longer marks a running process as stopped.
- The Windows sidebar no longer crashes or briefly collapses to icons while panes resize.
- Updated cryptographic dependencies for the constant-time issues in RUSTSEC-2026-0385.

## [1.7.5] - 2026-10-21

### Fixed

- The login screen says to tap the tokenstat logo 10 times to enable developer mode.
- Certificate checks reject distrusted emSign intermediates. This covers the CLI, the host, and the Mac, Windows, iPhone, iPad and Android apps.

## [1.7.4] - 2026-10-19

### Added

- The Mac chat workbench has a Simulator tab for local iPhone and iPad development. Choose a device and runtime, boot or attach it, and interact with its live screen beside the conversation. Touch, dragging, scrolling, keyboard input, clipboard transfer, Home, lock, orientation, appearance, Settings and full-resolution screenshots are available from the inspector.
- Simulator preferences remember a default device, pinned devices and whether to follow devices started by agents. Agents receive instructions for building, installing, testing and opening the exact simulator in the current repository's inspector. Hiding or detaching the screen leaves the device running, and only an explicit shutdown stops it.
- Fit, zoom, an expanded viewer and a draggable 3D device preview make phones and tablets comfortable to inspect. Compatible foldable iOS runtimes also expose open, halfway and closed postures. Installed Android SDKs add local phone and tablet emulators with live screens, touch, long press, keyboard and device controls.
- macOS and Windows agents can open a project's Inspector, Changes, embedded Browser or Terminal through explicit app actions, including showing changes after completing a job. Actions can select an inspector tab, open a preview or reveal an exact terminal session. Windows forwards links to the existing window and handles cold launches.
- Simulator setup cards explain missing Xcode tools, iOS runtimes/devices, Android SDK tools and virtual devices separately, with development-app, download, guide and refresh actions. The 3D preview uses solid generic hardware with live screens, rounded edges, rear cameras, side buttons and continuous rotation in every direction.

## [1.7.3] - 2026-10-19

### Improved

- Mac and Windows chats have a side workbench with tabs for Changes, Browser, Terminal and Inspector. Opening a tool keeps Inspector first and activates the chosen tool beside it. Review code and commits while the conversation stays visible, switch tools without starting over, and hide the pane while terminal sessions keep running. On Mac, the pane follows chat navigation across projects, keeps inherited tabs when hidden, and its divider resizes without rebuilding the chat shell.
- Mac repository switching reuses the inspector shell, and recent chat reports appear immediately while refreshing. Only fresh reports establish live status. Settings below the visible part of the inspector load as you scroll.
- Review on a chat's changed-files card opens the edits recorded for that turn, including after a commit or later edits. Repeated edits appear in order, with a separate Working tree view for current changes and commit actions. An edit without a recorded patch is identified clearly. Windows reviews use less memory for long sequences of edits, and delayed commit replies cannot replace a newer selection or cross an account change.
- Desktop image viewers open larger and have separate controls for enlarging the viewer and resetting zoom. Enlarging keeps the image inside the app, with navigation, Open and Save still available.
- The Mac download opens to a designed install window: the app and the Applications folder side by side with an arrow between them, the disk carries the tokenstat icon, and the art stays sharp on Retina displays and readable in light and dark mode.

### Fixed

- CLI updates briefly reporting another update was still running after it had finished, when another process was starting at the same time.

## [1.7.2] - 2026-10-18

### Improved

- On Mac, iPhone and iPad, starting a chat draws the interactive glass field and its pointer trails into the tokenstat logo. Its three glass bars refract the light while the first message prepares in the background. Quick sends open with their content ready; longer sends continue in the conversation. Reduced motion and transparency settings are respected.
- Tapping or clicking the new-chat glass sends waves through its folds, gently bending the light as well as lighting the ripple.
- New chats on Apple devices explain how to add a repository, choose an agent and send, with starter prompts and a remembered repository per account. On Mac, drop a folder onto the first-run screen to add it. Layered mist, light and dust give the glass more depth.
- Mac terminal and chat detail cards refresh while open, including usage, native session IDs and repository changes. Context shows reported token counts and capacity; an unreported count stays unknown.
- Home, Account and chat composers share plan-limit readings and refresh while visible. Overlapping refreshes share the vendor request, and background readings update every five minutes even when account sharing is off.
- On iPhone and iPad, tapping the login logo ten times enables developer mode and offers the existing Demo login on the sign-in page, including production builds. In iOS build 165, ten taps toggle it on or off, with matching confirmation, and the instructions sit above the terms in the same small, subdued type.

### Fixed

- First-message attachments failing with “No such file or directory” when a new chat has no storage folder yet, including messages held for Claude sign-in. Retrying keeps the original message and images.
- Local Mac debug builds crashing at launch after Developer ID signing. Embedded debug and preview libraries now use the app's signing team, with validation before launch.
- iPhone and iPad terminals jumping into long scrollback while typing or showing the keyboard. Caret scrolling now preserves the latest output or the reading position chosen by a drag.
- New local Claude and Codex sessions waiting for an hourly CLI scan to appear. The desktop helper checks archive freshness every minute, scans when five minutes old, and catches up after waking. Scheduled CLI uploads refresh the archive first; an open CLI dashboard also keeps scanning in the background.
- Older Codex SQLite quota readings hiding newer CLI readings. Quota windows now use the latest reported timestamp across both native sources.
- Plan-limit cards changing positions while refreshing. Cached and live readings now use the same provider order, keep existing readings visible, and preserve failure warnings until a refresh succeeds. Claude quota reads use a five-minute automatic cadence and respect rate-limit cooldowns, including after restarting the helper.
- Late Account settings reads undoing a sharing edit, phone plan-limit cards blinking to placeholders during automatic refresh, and scheduled uploads using a stale archive while another scan is still running.
- Sharing edits and widget cache refreshes replacing current quota readings and clearing failure status. Newer background readings now reach the shared store, and renewing Claude's login preserves its five-minute quota cache.
- New-chat repository discovery replacing a remembered remote folder with an early local result, and a completed folder drop changing a newer selection.

## [1.7.1] - 2026-10-17

### Improved

- Mac and Windows tool configurators can update or repair installed tools with Reinstall. Windows now offers the tool's model, effort and other supported settings in the same form. Reinstall shows the official installer command, asks before replacing an installation, and keeps unsaved settings in the form. Failed downloads report an error, and remote installs wait for completion without automatically rerunning after a lost connection.
- The new chat screen on iPhone and iPad sits on a deeper, opaque background. The light, the ripples and the prism read as part of the app rather than as frosted glass over nothing. The Mac keeps its window glass.
- The Android new chat screen keeps as much of itself as the keyboard leaves. The heading steps aside only when the room is genuinely too small, and the repository, the agent choices and the composer stay together in the middle of what is left rather than being pushed around. On phones that used to slide the whole window out from under the keyboard, the page now makes room for it instead.
- The Android new chat screen says why it cannot send yet, instead of leaving Send grey with no explanation, and marks the repository choice until one is made.

### Fixed

- OpenCode chats, automations and workflows support v2 installed as `opencode` or an existing `opencode2` alias, while keeping installed v1 agents compatible. Model flags follow the selected CLI, reasoning variants are checked against the model catalog, and unavailable native sessions restart with the saved conversation history. New agent installations use v2 and leave installed executables and wrappers alone.
- OpenCode v2 asks Tokenstat before running tools in Standard mode. Interactive runs keep the chosen model and effort, and local-model settings work with both CLI versions.
- Starting a chat on iPhone or iPad with no computer on the account. New chat now says what is missing and offers machine setup, or the plans screen when the account has no remote, instead of a composer that cannot send.

## [1.7.0] - 2026-10-16

### Added

- Start a chat from a dedicated composer on Mac, iPhone, iPad, Android and Windows. Choose an existing repository or add a folder, attach files and images, and set the agent, model, effort, working style, permissions and supported fast mode before sending. Drafts stay with their repository.
- The new-chat screen on Apple devices has layered violet glass that responds gently to movement and clicks, with support for reduced motion and transparency.
- Use slash commands to inspect context, usage, tools and MCP servers, view goals and subagents, stop work, or compact supported Claude and Codex conversations.
- See reported goals, plan progress and subagent tasks in the chat activity summary and inspector. Reported plans appear as live checklists in the conversation, with completed, current and upcoming steps. Activity details open sections with reported content automatically and remember manual collapses. Available information follows each agent's capabilities.
- Copy chat, terminal and native agent session IDs from session details. Handoffs retain earlier session references and saved transcript locations so agents can follow the conversation across sessions.
- Browse chat images in compact galleries and open a viewer to navigate, zoom, save or open an image. Images read or captured by tools appear beside the relevant step.
- Pull and Push detect repositories that use Git LFS and transfer large-file objects with the reviewed commits. The Apple setup panels can enable LFS on the host or install it on a Mac with Homebrew, while preserving existing Git hooks.

### Improved

- Projects are now called Repositories, bringing Git repositories and ordinary working folders together in one place.
- Chat inspectors use compact, expandable cards with primary controls always available. Context usage, conversation totals, recent history, tools and MCP connections are easier to inspect together.
- Supported Claude and Codex chats accept steering messages and attachments during an active turn, with steering marked in the transcript.
- Drop files and images throughout an open chat on Mac, Windows, iPad and Android. A single highlight covers the chat and composer. On Mac, screenshot drops also work when their temporary file is unavailable.
- Automatic attachment previews support files up to 5 MiB. Images available locally can preview above that limit, and large images use bounded previews.
- Image-heavy chats reuse decoded previews on Apple devices and Android. Windows avoids rebuilding hidden inspector details, and opening long conversations does less repeated transcript work.
- iPhone and iPad work overviews retain completed and failed work for an hour. Terminal results survive sign-in, and the Dynamic Island makes reconnecting and failed work clearer.

### Fixed

- Sending and resuming long conversations, previewing local images and screenshots, and keeping attachments when steering capabilities change.
- Steering messages getting stuck as failed when live input becomes unavailable during delivery on Apple devices and Android. The app rechecks the turn, retries eligible live input once, and keeps unsent messages queued.
- Jump to latest on Mac keeps the conversation ready to send while its newest messages load. A new-chat agent choice applies only to that creation, and failed or abandoned setup cleans up the new conversation.
- Final messages, tool results and screenshots getting lost when an agent exits quickly or leaves a large amount of queued output.
- Native compaction in plan mode, after instruction changes and when Codex resumes another task first. A late Claude result no longer ends a turn before queued steering input is consumed.
- Stopping work after switching chats, and Windows steering messages being left paused when a turn finishes during attachment upload. These messages send normally once the chat is idle.
- Windows new-chat drafts being claimed by an automatically displayed repository before a folder is chosen.
- Android chat status spinning while offline and losing its last report after a failed refresh. Image previews retry after connection recovery while the chat stays open.
- Git LFS pulls reporting success with pointer files, and failed checkouts leaving new files that block a retry. Missing payloads can be recovered by retrying the pull, and pushes refuse disabled LFS uploads before publishing the branch.
- Remote LFS setup, pulls and pushes timing out during quiet work or being started twice by an automatic reconnect.
- Pull and Push dialogs closing when the Mac inspector hides in a narrow window, and resize cursors lingering over hidden pane dividers.
- Mac titlebar dragging on the new-chat screen, and image-viewer dismissal by clicking its dimmed backdrop.
- Mac terminal details opening while hovering through the sidebar; use the info button, just as with chats.
- Mac repository chat lists staying on loading placeholders after starting a new chat or verifying the account, until the repository was opened manually.
- Session history staying stale after a transcript is replaced on Windows, and chat setup failing after the inspector refreshes.

### Security

- Updated dependencies and build tools, including fixes for vulnerable Android build-tool libraries.

## [1.6.3] - 2026-10-14

### Added

- Mac and Windows terminals show status reported directly by supported agents, including working, completed and failed turns, requests for approval, answers or sign-in, and progress when available. Older agents keep the existing status detection.
- iPhone and iPad Live Activities offer one work overview across connected computers, covering chats and terminals. See working, waiting and idle counts, with attention items first, shortcuts to known sessions, and offline computers clearly marked.

### Fixed

- Terminal attention notifications clear when the agent resumes or the process exits. Opening a prompt silences its notification while keeping its waiting state until the agent clears it.
- Older mobile apps, hosts and websites retain the existing per-session Live Activity integration when the combined overview is unavailable.
- App updates reject malformed UTF-8 ZIP entry names before writing those files.

### Security

- Updated the TLS library with upstream security fixes.

## [1.6.2] - 2026-10-13

### Changed

- Mac chat details open from an info button beside each conversation, including the selected chat. The card stays open until dismissed, without appearing while browsing the sidebar.
- Mac chat previews load more efficiently while browsing conversations.

### Fixed

- Mac chats no longer appear blank after switching between conversations with arrow keys or opening chats quickly.
- Mac chat loading recovers from interrupted and failed reads without needing to switch away and return. A reset during recovery no longer leaves loading stuck.
- Windows automation and workflow edits made while a save is in progress can be saved again without a false conflict.
- Remote terminal sessions release unused memory after their final output has been read.

## [1.6.1] - 2026-10-13

### Changed

- Mac, iPhone, iPad and Android chat composers use a compact routing icon beside the agent picker, with the same active tint and rounded shape as Fast mode.
- Mobile search and form headers offer a keyboard-hide icon while typing, without clearing the entered text or closing the screen.

### Fixed

- Mac project views and sidebar chats show loading placeholders while the host starts, and distinguish failed reads from confirmed empty lists.
- iOS terminal key bars keep their content height, and changing connection or catch-up status stays in the header without resizing the terminal while typing.
- Active relay connections periodically retry authenticated direct routes, and network changes clear discovery cooldowns so a reachable LAN route can recover.
- The Mac host helper associates local-network permission with the signed app in System Settings.

## [1.6.0] - 2026-10-12

### Changed

- Windows chat routing settings and status live in the inspector alongside conversation details, keeping the composer focused on writing messages.
- Muse model choices refresh from the installed agent's catalog, including Muse Wonder 1.0, while retaining the existing Spark Contributor choices.
- Muse subscription limits show the account's 5-hour and weekly usage, reset times and plan without starting a model turn.

### Fixed

- npm-installed agents are discovered under configured user prefixes even when those directories are missing from the desktop helper's PATH.
- Starting the app and helper together keeps one stable pairing identity.
- Remote connections recover when a peer stalls partway through the first encrypted frame, instead of leaving reads and writes stuck.
- Windows routing settings preserve a preferred destination outside the fallback list, distinguish models and effort in the preferred picker, and tolerate invalid reset timestamps.
- Usage reports reconcile recovered and live sessions before ranking sources, preserve provider totals across scans, and keep future-dated or extreme values from distorting calendars and charts.
- Concurrent device and account updates preserve the latest owner and permissions. Repeated approval cannot restore a workspace grant after it has been revoked.
- Chat, SSH, terminal and screen sessions reject late replies from an old host or account, retain final output, and cancel interrupted file transfers without sending data to a new destination.
- Automation and workflow edits keep their drafts and run state across refreshes, account changes and delayed responses on desktop and mobile.
- Installers and app updates preserve existing configuration and unrelated files during replacement or rollback. Windows archive and installer failures now stop packaging.
- Concurrent workspace saves on Windows retry temporary file-sharing denials, keeping the registry readable and complete.
- Android remote-screen gestures and keyboard shortcuts no longer turn pinches into clicks or lose modified letter keys. Apple and Windows client state fixes keep loading, navigation and saved work tied to the current view.

## [1.5.0] - 2026-10-11

### Added

- Routing has its own section with a mode summary and setup action, plus a shortcut beside the chat agent selector on Apple devices. Choose fallback agents, models and effort, wait for a reported usage reset, or return to a preferred model on the next turn after reset. Fallbacks take priority over waiting; a reported reset remains available if another agent fails. Separate settings cover throttling, service outages, sign-in and failed turns. Routing activity keeps the reasons, switches and errors for review. Automatic continuation is opt-in, preserves history, files and permissions, and pauses when delivery cannot be confirmed.

- Chat files use resumable transfers with integrity checks, progress and cancellation: up to 256 MiB locally or over a direct connection, and 64 MiB through relay. Relay uploads and downloads ask first and show the remaining allowance when available.
- Chat attachments include videos, archives and documents, with Save/Open actions on every client. Apple devices keep large draft originals on disk and show a poster and duration for downloaded videos. Agents can return files through their existing output-file links.

### Changed

- The Mac startup logo inherits the sidebar's glass appearance and tint strength, using the default Liquid Glass appearance before any preference is saved.
- Chat settings have clearer section headers and a prominent Routing action. On Apple devices, Chat Detail follows the conversation name. Routing settings and activity expand from the whole row; narrow phones give model and effort their own rows.
- Pending Push counts appear in an accent badge. Successful Git notices and success toasts dismiss after ten seconds; errors remain available for review.

### Fixed

- Windows keeps Send visible when chat setup, routing and agent notices are open together.
- Limit notices scroll with the conversation on Apple and Android devices, keeping the message field available. Android routing setup lives in its own section near the top of chat settings.
- A failed duplicate import of a large original file on Apple devices preserves the retained original. Cached file results respect a cache purge, resumed downloads begin a fresh retention period, and changing a success toast into an error cancels its dismissal timer.
- Damaged routing metadata cannot prevent stopping a chat turn. Windows uploads recover from an interrupted local transfer receipt.
- Claude sign-in refusals apply the routing setting for authentication failures.
- Usage scans include Codex chats started by tokenstat in private homes, so their usage appears alongside ordinary Codex sessions without manually scanning each chat.
- Changing a chat's model or speed on Apple devices no longer causes a false conversation conflict on the next message. Reviewed messages can be sent with the latest chat in one action.
- Chat recovery reconciles an idle runner and can request a cooperative stop from another helper. Unconfirmed deliveries keep their saved copy while you write a new message; Windows distinguishes a refused message from an uncertain delivery.

## [1.4.1] - 2026-10-09

### Changed

- Commit history shows a public picture beside each author when one is available, on Mac, iPhone, iPad and Windows. Your own commits keep your account picture when you have set one.
- The Windows account page shows the picture, name, tier mark, handle and server, with a link to the profile.
- Windows toolbar and sidebar icons are drawn at the size they appear.

### Fixed

- A Windows update installs only a release newer than the app already running. A staged copy that is not newer is removed, so a restart cannot replace the app with an older one.
- Restarting to finish a Windows update asks first while a terminal session or an agent turn is still running. The restart ends that work.
- The Windows helper starts outside the install folder, so an update can replace the folder. Browser data that an older build stored there moves with the app, and signed-in sites stay signed in.
- A development copy of the Windows helper left running no longer keeps the installed app attached to that older helper.
- Windows chat rows keep their action labels visible. A changed file in the project inspector shows its name first, then what happened to it, instead of a path that wraps to one letter per line.
- Opening a Windows chat tab while its tab strip is still loading no longer quits the app.
- Installing an agent on Windows runs from the home folder, so the installer does not load the app's own libraries and fail.

## [1.4.0] - 2026-10-07

### Added

- Retained iPhone and iPad chat and SSH sessions across wide and compact
  layouts, with project navigation, recent chats and active terminals in the
  iPad sidebar. SSH connections appear in a separate Servers section.
- Android tablet project section navigation keeps Terminals, Chats and Changes
  within reach. Resizing keeps the open project and chat draft, and Recent Chats
  stays separate from the project list.
- Markdown tables in Android chats, with column widths that follow text size.

### Changed

- Chat transcript projection runs away from the Apple UI executor, with
  bounded tool snippets, shared reads and stable reading-position handoffs.
- SSH setup keeps wizard progress and drafts, preserves the six-step intro,
  and uses exact staging receipts when cleaning up pairing codes.
- Account, vault, tunnel and watching operations retain their original login
  ownership through reconnects and account changes.

### Fixed

- Empty iOS transcript views reread the latest page on reconnect rather than
  polling past history. Empty reads cannot replace a known history's offline copy.
- Apple and Windows conversation lists can load while backend and persona
  requests are slow or fail. Mac chat views retry on reconnect and foreground.
- Transcript and conversation-index read failures report errors instead of
  successful empty history. Directory reads refresh indexes written by another
  helper, without adding index reads to streaming polls.
- Same-account relogins cannot reuse an earlier login's pending Apple chat
  read or publish its late mutation response.
- Android setup cleanup and watching leases carry the receipts required by
  the updated shared backend.
- Pairing cleanup preserves codes belonging to a newer setup attempt, and
  interrupted setup locks recover without disrupting another active attempt.
- Encrypted vault operations keep the account and server address that started
  them, including custom server paths and IPv6 addresses.
- iPhone and iPad chats keep messages clear above the composer area in
  portrait, landscape and folded layouts. Layout settings now sit directly
  below Notifications.
- Sidebar chat selections retry when a connecting machine's conversation
  reader finishes loading, instead of leaving the project chat list open.
- Mac terminals opened from sessions started on another device retain the
  Mac's measured size instead of replaying the other device's size on display.

## [1.3.0] - 2026-10-07

### Added

- Grok chats gain a per-conversation fast-mode switch for models with an
  available fast variant. Default/Fast applies to the next turn, with guidance
  about higher cost and faster subscription-allowance use.
- Plan-limit widgets on Apple and Android with dynamic one/multiple-provider
  selection, circle/bar percentages, reset times and dated cached readings.
  Choose 5-hour, weekly, both or highest-usage windows; circle layouts fit four
  readings in a small widget. Android adds one-row allowance cards, a compact
  activity layout and a Quick Launch widget down to one cell.
- Optional charts in Usage at a Glance keep Today and Week totals visible.
  Widgets show one compact reading age, with clear refresh progress and feedback.
- Android recent/pinned project shortcuts, account-scoped AppSearch discovery,
  text Share/Direct Share into chat drafts, and contextual response sharing.
  Supported system assistants can search projects, read cached usage and create
  notes through experimental AppFunctions.
- iPhone Live Activities for foreground-observed chats and project terminals
  on compatible hosts: branded Lock Screen/Dynamic Island status, elapsed time,
  waiting and completion states, exact-session navigation and background APNs
  updates.
- Android usage widgets with light/dark appearance, per-widget day/week
  switching and background refresh; launcher shortcuts, a Workspaces Quick
  Settings tile and a notification action for reviewing live agent requests.
- Configurable usage and project widgets for Mac, iPhone and iPad, including
  iPad extra-large layouts and iPhone Lock Screen accessories. Choose a period,
  appearance, favorite project or screen, and refresh usage from the widget.
- Clean glass and pure black Apple widget appearances, configurable accent
  tints, and Lock Screen launchers with the tokenstat logo.
- Shortcuts and Siri actions for screens, project sections, search, usage and
  activity streaks, with account-scoped Spotlight project discovery and the
  latest Apple content-opening and search schemas on supported systems.
- Quick Access controls for Control Center and supported Lock Screen and
  Action button slots.
- A paired Apple Watch app focused on Today/Week activity, plan limits and
  actionable requests, with branded light/dark/tinted icons, Shortcuts and
  activity/allowance/request complications. Review pending agent requests,
  Allow Once, Always Allow for that chat or Deny after the host revalidates
  the exact live request.
- iPhone Duo support. Opened, it uses the iPad layout, and folded, the phone
  layout. It switches as you fold and keeps the open chat, the connection to
  your computer and the data on screen. iPhone and iPad layouts follow the
  window's size rather than the device, so Split View and Stage Manager get
  the wide layout whenever there is room for it.

### Changed

- Shared plan-limit fetches follow the account plan's sync interval, with a
  five-minute minimum and hourly fallback. Mac widgets pick up updated local
  readings without fetching vendors again.
- Watch sync uses a visible refresh icon and clearer instructions to open
  tokenstat on the paired iPhone for the first sync or when disconnected.
- Subscription purchase actions show recurring charges and renewal terms
  beside the button on Apple and Android.

### Fixed

- Chats wait briefly for the process exit status after terminal output closes,
  so successful runs are not prematurely marked as failed.
- Refreshing Apple Watch plan limits no longer depends on the usage calendar
  being available.
- Apple Watch shows a reminder to review more requests on iPhone when there
  are more pending approvals than the Watch can display.
- macOS release signing checks the app and widget profiles before notarization
  and avoids unsupported stapling attempts on standalone CLI binaries.
- iPhone Live Activities give the running timer a bounded layout and use a
  compact Lock Screen layout for larger text. Live Activities and the Apple
  Watch app use the existing three-color app logo; complications keep system
  tinting where required by the watch face.
- Codex runtime diagnostics remain in raw logs instead of appearing as agent
  replies. Actual tool failures and failed turns remain visible in chat.
- Stopping a Codex chat interrupts its active turn and lets the agent persist
  canceled tool results before shutdown, preventing missing-output history on
  resume. Unresponsive agents still stop within a bounded deadline.
- Muse compact tool rows recover logged commands, file paths, skill names,
  search queries and todo counts, including retained older tool results.
- Grok's paid fast variants are not mistaken for cheaper models for automatic
  work. Timed-out model-list commands stop their child process trees cleanly
  on Mac, Linux and Windows.
- Live Activity starts retry after offline launch or late account verification;
  streamed chat updates no longer interrupt activation. Tapping an activity
  opens the correct remote chat or terminal, including retained terminal output
  after completion. Waiting clears promptly after the last approval, and late
  status updates cannot revive completed runs or cross an account change.
  Token registration recovers after an offline start and duplicate activities
  are avoided.
- Project refreshes on iPhone and iPad discard late terminal/chat responses
  after an account or computer change.
- Android 12 and later retain widget configuration and compact allowance
  resizing. Widget failures display refresh feedback after account verification,
  and stale plan-limit readings are explicitly marked as cached.
- Android shared text stays queued until it has been saved to the chat draft,
  including when draft storage is full or the incoming text is too large.
- Android Pull and Push use matching buttons and opaque full-screen review
  forms. Vault management and unlock fill the phone screen,
  with actions kept above the keyboard. Empty SSH libraries place their Add
  action directly below search instead of halfway down the page. Searches with
  no matches offer Clear search. Recovery codes use a keyboard without
  autocorrection.
- Android push recovery distinguishes an unreachable computer from a missing
  receipt before offering Retry. Closing a Git review ignores late responses.
  Saved push operations keep their identity while an older computer needs an
  update, without calling unsupported recovery methods.
- Android reads capabilities from the connected computer, so Pull in Changes,
  the New pull request flow and chat-question answers become available on
  supported computers. Temporary connection failures retry, and changing
  accounts or computers clears the previous computer's capabilities.
- Improved async runtime cleanup for child processes, timers and task queues.
- Rust installer updates preserve the pinned compiler across CI, preview and
  release builds instead of requesting unreleased compiler versions.
- Android widgets reject malformed calendars and unknown fetch ages instead
  of presenting them as fresh or unlocked usage. Sign-out blocks survive process
  restarts, and launcher update failures no longer interrupt account cleanup or
  background refresh bookkeeping. Missing widget services and scheduler failures
  are handled without crashing or leaving a queued refresh indicator stuck.
- Android signed-out startup completes account verification; late account updates
  and project indexing cannot restore another account’s metadata.
- Apple widget configuration labels explain that full-color style/accent settings
  follow the system in Clear/Tinted mode. Quota refresh remains independent of
  calendar access, and expired allowances no longer imply fresh zero usage.
- Replaced an unreadable Watch fallback icon. Apple store-icon checks validate
  compressed image data as well as metadata, checksums, filters and dimensions.
- Loading placeholders no longer drift across the screen while a landscape or
  split layout settles.
- Profile pictures that fail on a slow or dropped connection load by
  themselves once the network answers, instead of staying as initials.
- The Mac sidebar holds a project's chat order while the pointer is over it,
  so hover cards no longer flash open and shut while chats are running, and a
  click lands on the chat you aimed at.
- The Mac app no longer opens with an empty project list when the account
  finishes loading during launch, and retries while the background service is
  still starting.
- Mac sidebars and the inspector follow the window while it is being resized,
  not only when the drag ends.
- Home streak figures on the Mac stay whole in a narrow window, moving under
  the greeting instead of wrapping digit by digit.
- The iPad sidebar's account picture shows its plan badge clearly.

## [1.2.0] - 2026-10-05

### Added

- A lightning control beside chat attachments for Codex and supported Claude
  Opus models. Default/Priority is saved per conversation, with provider-specific
  guidance about faster responses, usage limits and paid credits. Supported CLI
  versions can apply a speed change to the next model request during a turn.
- A Glass sidebar switch and opacity slider in Settings → This Mac. Full screen
  and Reduce Transparency use an opaque sidebar.
- Mac and Windows remember which sidebar sections are open and let you
  reorder Projects and Servers.
- A guided New pull request flow on Apple, Windows and Android: choose a
  branch, select and review files to commit, publish the branch, then write
  a title and description. Draft is the default, and matching open pull
  requests are reused when retrying.
- Chat sign-in guidance for installed coding agents. Open the agent's
  terminal on the chat's computer, follow browser or code instructions,
  and check sign-in without losing the chat draft. Cursor and Muse join
  Claude and Codex. On Mac, iPhone and iPad, Claude, Cursor and Muse
  authentication failures offer guided sign-in and a retry with the original
  text and files. Codex and Muse sign-in open the page in your browser and
  copy the one-time code. A message held for sign-in keeps its text and files
  until you choose Continue.
- Cursor chats can ask before running tools in Standard mode. A short note
  can steer the next step of a running Standard chat. Plan mode stays
  read-only.
- Four chat detail levels on Apple, Windows and Android. Compact, the default,
  shows one quiet line per step, with the lines each edit added and removed,
  Codex edits included. Opening a line shows the step's output or diff
  without a card around it. Minimal folds thinking and tool steps between
  visible replies, Standard folds thinking and runs of reads, and Detailed
  shows every step with its output open. Every reply, including progress
  updates between tool calls, shows at every level, as do approvals, failures
  and handoffs. Existing detail choices are remembered.
- Finished chat turns list the files they changed and their added and removed
  lines. Review opens the project's Changes, where files can be read,
  committed, pushed and turned into a pull request. Desktop chats open Changes
  in a full tab. Chat lists show the last known pull request state.
- Pull beside Push in Changes on every client. Review fetches the branch's
  upstream, then Pull brings in exactly the reviewed commits, fast-forward
  only. Uncommitted work and branches that need a merge are left for you to
  resolve. The same panel offers Create PR or the branch's existing request.
- Agents can ask you a question in the chat, with choices to tap or an
  answer of your own. In a chat that runs without asking first, the agent
  never stops for it: it says what it is going with and keeps working, and
  your answer reaches it on its next step or as the next message. If Stop or
  a new message means an answer never reached the agent, its question opens
  again.

### Fixed

- Cursor plan usage reads the current sign-in from the Cursor app as well
  as the CLI, so an expired CLI login no longer leaves last cycle's limits
  on screen. Expired sign-ins say when they expired and how to renew them.
- Cursor reconnects no longer repeat replies when the stream changes its
  chunk sizes. Cursor's own authentication refusal offers sign-in without
  treating another tool's login error as a Cursor failure.
- A Muse chat that needs sign-in ends with a sign-in message instead of
  waiting indefinitely or showing a device code in the conversation.
  On Mac, iPhone and iPad, guided Muse sign-in starts waiting for browser
  approval automatically, including when the chat runs on another computer.
- Resumed Codex turns use the chat's current project folder and keep earlier
  messages from appearing again in the new turn.
- The main Changes review keeps its contents and reading position during
  background refreshes, avoiding repeated redraws. Chat detail controls use
  the app's themed selector and action buttons.
- Codex edit counts start from the files as they were before the turn,
  including uncommitted work, newly created files and deleted files.
- Large single-line JSON changes render in bounded pieces on desktop, with
  access to the complete diff. Inspector previews refresh after file saves,
  release their source when closed, and offer Retry when a diff cannot load.
- opencode no longer suggests signing in. Its free models work without an
  account.
- Chat links have visible accent underlines. The Mac asks where to open a
  web link, shows the full URL, and can remember your browser choice.
- Retained Mac screens keep finite dimensions during startup and resizing,
  avoiding invalid view geometry that could crash native controls.

## [1.1.0] - 2026-10-03

A simpler desktop. Machine-wide places move to an icon rail, the sidebar
lists your projects with their chats and terminals, and each screen has
one toolbar row. A project can open another branch in a folder of its
own. Notes gain formatting, Tasks are a three-stage board, Devices fit in
one list, and the characters are plush toys that keep their shape. A short
note can steer the next step of a running chat, and desktop terminal tabs
can mix local coding tools with saved SSH servers.

### Added

- Worktrees: work on another branch in its own folder, next to the one
  you have open. Start one from the foot of the branch picker, choose a
  branch prefix, and it opens as a project. On the Mac, iOS, Windows and
  Android, for a computer on this version or later.
- Formatting in Notes on every client: heading, bold, italic, bulleted
  list, checklist, quote and code, applied to the selection, with Undo.
  A note can be read as a preview.
- Search on the Devices screen.
- A clearer Add your first project screen on every client.
- Windows chat replies render headings, lists, tables, links and code.
  Update progress and a restart button appear above the sidebar account row,
  and updates can be checked from the account menu.
- Windows project and chat menus can rename, fork a finished chat, and
  pin work to Home. A browser or terminal can sit beside a chat.
- Phones gain chat and project menus, terminal rename and duplication,
  usable Home pins, and automation templates and sorting.
- Project browsers remember the last page and eight recent ports, separately
  for each account, computer and project.
- Send a short note to the next step of a running chat on every client.
  Pending notes can be edited or cancelled, and survive a host restart.
- Mac and Windows launch saved SSH servers from the project terminal launcher.
  Local coding tools and remote terminals share tabs and split panes, including
  the terminal beside a chat. Split panes can swap their left and right positions.
- Desktop chat and terminal hover cards show status, model, usage, last activity
  and Git changes. Additions and deletions use their usual green and red; the
  changes box uses the app's colours with normal readable text.
- The Mac keeps local diagnostics for stalls, memory and calls to help
  investigate performance problems.

### Changed

- The Mac and Windows window is an icon rail beside a project sidebar.
  Each project lists its five latest chats and its running terminals,
  and its sections are tabs in the bar. On macOS 26 and later the
  sidebar is dark frosted glass. The sidebar and inspector are resizable.
  Both remember their widths. Windows keeps its opaque surfaces.
- Workspaces are called Projects everywhere a person reads it. On desktop,
  New chat asks which project the chat belongs to.
- On Mac and phones, chats that were opened and never used no longer fill the lists, and
  Home's Continue shows only work that can still open. On Android a chat
  row is its title and one line, so about twice as many fit.
- New chats start in Execute, even when the previous chat used Plan. Windows
  remembers the agent, model, effort, permission choice and persona.
- Windows project terminals gain a Bypass switch for tools launched there.
  New Windows chats start on Don't ask unless a saved choice says Ask first.
- The chat composer names only the settings you changed, and its
  permission switch reads Ask first or Don't ask instead of Ask or Bypass.
- On Mac and Windows, Automations are a table that fits a normal window: name, schedule,
  project, next run and last run, sortable, with Run now at the row's
  end. Templates and scheduler settings are one click away.
- Tasks are a To Do, In progress and Done board. On Mac and Windows,
  To Do and In progress have a New task row. Phones pick the stage at the top.
- Devices show one row per device with one way into its details, and
  rarer actions such as rename, revoke and forget sit in one menu. A
  phone's details explain how to use it instead of offering Connect.
- Insights draw charts on every client, and daily charts keep a gap for
  a day without usage instead of closing it up.
- The characters are soft plush shapes in the same colours: a ball, a
  star, a heart and a tortilla. Each keeps its shape while it rolls,
  turns, blinks and shows its mood.
- Money figures say API list price, and plan limits say how much of each
  coding tool's subscription is left.
- Untouched starter personas use familiar names such as Ruby, Milo and Daisy.
- Account avatars keep their colours. On desktop the profile ring stays subtle
  until hover or keyboard focus, with gentle motion that respects reduced motion.
- Server launchers and SSH tabs use friendly names instead of exposing addresses.

### Fixed

- Resizing the Mac window, most of all on Home, does far less work, and
  hidden screens stop animating.
- Opening a chat no longer freezes the Mac while the keychain is slow to
  answer.
- A file change in one project refreshes only that project, and an idle
  computer answers about a quarter as many background requests.
- A long chat shows its latest turn sooner after opening.
- Phone and iPad project navigation keeps chat actions within reach. Chat rows
  can delete a conversation on iOS, and file changes wrap to the viewport with
  scrollable headers so long paths and large text leave room for the diff.
- Android keeps unsent writing when switching conversations or leaving a chat.
  Older queued messages can be reviewed and recovered into the current account.
- Closing or reopening a remote browser keeps its listener ownership intact,
  and stale account responses cannot replace the current page or saved ports.
- Starting a coding tool in a remote project waits for the browser tunnel to
  become ready instead of failing while the connection is still opening.
- Devices puts remote access controls beside the computer they affect, and
  offers Sign in when a removed computer or revoked login needs reconnecting.
- Windows agent replies keep long lines, emoji and accented text intact.
  Stopping a chat also stops the launcher's child processes. Private chat
  homes follow the coding tool's sign-in and sign-out, and startup notices
  no longer appear as replies.
- In a narrow window the project bar, chat composer and terminal controls
  stay readable on the Mac, and the chat composer wraps on Windows.
- Chat rows respond across their full width. Mac project New chat opens the
  composer reliably, and sidebar menu icons remain visible on macOS 27.
- Desktop hover cards close after leaving both the row and card. Switching,
  collapsing or swapping Windows terminal panes keeps their sessions and output.
- Notes keep formatting, selection and undo history when changing views.
- Creating, listing and cloning Windows worktrees uses paths Git can open,
  and the update prompt appears only for computers that need a newer host.
- Forking a chat starts with fresh permission grants, and reopening a steered
  Codex chat keeps its session and pending note.
- Natural-language automation templates launch the coding tool correctly on
  every client. Windows Run and Stop buttons become available after loading.
- Android plan upgrades prorate the remaining period, downgrades wait until
  renewal, and a purchase cannot switch to another account while the sheet opens.
- Invalid language-table values fall back to readable text and cannot alter
  technical paths, terminal keys or HTTP headers.

## [1.0.8] - 2026-09-21

Windows chat gains Follow, collapse, and Show/Hide output. Switching
windows no longer kills a terminal or SSH session, the editor stays
responsive on large files, and the branded Windows installer ships on
the GitHub Release. Mac terminals keep a drag selection while Codex
streams. Linux host auto-update restarts only the host service.

### Added

- Follow, Jump to latest, and Show/Hide output on Windows chat, matching
  the Mac. Long tool output starts collapsed.
- A branded Windows installer, `tokenstat-<ver>-windows-x64-setup.exe`,
  with the tokenstat mark and LICENSE. It ships on the versioned GitHub
  Release. The website marks the Windows app as a review build.

### Changed

- The workbench folder chip on Windows is square.
- The Windows editor waits before re-highlighting, so typing in a large
  file no longer stalls the window.
- Installing OpenCode 2 from the launcher uses the official opencode.ai
  v2 installer. On Windows the tile now offers `npm install -g @opencode/cli`.
- Unsigned `-dev` artifacts stay in GitHub Actions. Preview no longer
  publishes a GitHub Release.

### Fixed

- Several windows of the same harness in one folder each show their own
  usage. They used to share one log's totals, including when two windows
  started close together.
- Collapsing the Windows left sidebar no longer leaves GLOBAL on screen
  or hangs the window.
- Switching windows, terminals, or SSH sessions on Windows no longer
  closes the process or leaves a blank pane.
- Drag-selecting text in a Mac terminal keeps the highlight while Codex
  is streaming. The selection used to vanish on every linefeed.
- A remote machine without workspace permission cannot check for or apply
  host updates.
- Linux host auto-update asks systemd to restart only `tokenstat-host.service`.
  It no longer exits the process itself, and it will not stop if it is
  running inside a login session.
- Usage money totals cap instead of overflowing or crashing on a huge
  counter.
- CLI reports strip control characters from session labels before they
  reach the terminal.

## [1.0.7] - 2026-09-20

The Windows app arrives as a complete desktop client beside the Mac,
Android matches the iPhone client screen for screen, and Mac Insights
gains an All devices view. The CLI runs faster and shows daily value.

### Added

- A Windows desktop app at Mac parity. Sidebar, Home with the activity
  heatmap, Insights with the daily chart, Devices, Account, the four
  boards, and workspace pages with the inspector column. Real terminals,
  bidirectional screen sharing, the persona characters, live sessions in
  the sidebar, install and update flows, and a helper that restarts on
  failure.
- Android at iPhone parity. Home, tabs, billing, legal, devices,
  workspaces, SSH, launch, chat queue, notifications, pull requests, and
  sign-in match the iPhone client, sheets and dialogs use the theme, and
  push registration reaches Android.
- All devices in Mac Insights. A scope switcher flips between This device
  and synced usage across every device, with a filter over models,
  harnesses, and days.
- Commit Review all on Windows. A commit opens its whole diff in a
  workbench tab, like the Mac.
- A dismiss control on the sidebar connection warning. Dismissing hides
  it until the failure set changes.

### Changed

- The CLI uses the website's violet and pink palette. Activity heatmaps now
  shade total tokens including cache, using the website's quartile scale.
- The interactive CLI opens faster by loading other reports on first visit
  and reusing model prices. Tab/Shift+Tab switch reports, Page Up/Down move
  by a screen, and Home/End jump to the beginning/end of a report.
- Summary and Daily show today's usage and estimated API value. Daily,
  Weekly, Monthly, Projects, and Sessions show per-model list-rate value
  totals, including in JSON. Partial values carry `+`, estimates carry `~`.

### Fixed

- The model picker lists Muse and Claude models again. Both showed only
  Default; the Spark set and the haiku and sonnet aliases are back.
- Pricing updates apply even after large list-rate moves when the local
  rates went stale.
- Monthly session counts respect the selected date range and filters.
- Scrolling stops at the last full page instead of leaving a nearly blank
  report below the last row.

## [1.0.6] - 2026-09-15

### Fixed

- An account that has not claimed a handle yet works everywhere. Chat,
  pins, recent places, search history, saved work, biometric vault
  unlock, and sign-out cleanup previously needed a handle and silently
  did nothing without one. They now use the account itself as the
  identity, and the login output no longer invents one.

## [1.0.5] - 2026-09-14

Automation graphs arrive on phone and iPad, the iOS editor gains line
numbers with find and replace, tasks run durably across Apple clients,
and updates and usage reporting get more careful.

### Added

- Automation graphs on phone and iPad. Create, edit and delete graphs,
  edit steps and connections, draft a graph from a prompt, and save with
  revision checks. Run history is kept, and undo is validated by the host.
- An iOS editor that keeps up. Line numbers and change marks, find and
  replace, protection against concurrent writes with save states, editing
  from diffs, and review-all on iOS.
- Durable tasks across Apple clients, with an adaptive host-wide task
  board. Task results route to folder changes and history.
- Scheduled jobs authored from phone and iPad, with complete run history,
  host-wide queue settings, and the host timezone shown for the next run.
- Workspace tools beside chats and terminals: a resizable browser pane
  with a toolbar button, Auto commit started from phone and iPad, and
  committing reviewed file selections plus pushing reviewed branches from
  Apple clients.
- Extended workbench shortcuts with native discovery.
- A forwarded browser beside work on iPad, and folder expansion that
  survives navigation. Job context is preserved across adaptive layouts
  on iOS.
- A monthly usage view in the CLI, machine-readable scheduler output, and
  model values inside JSON reports.

### Changed

- Update checks prefer cached release metadata from tokenstat.ai and reuse
  GitHub authentication. Downloads proceed when the host is already current.
- Usage blocks follow the CLI timezone, and monthly sessions count distinct
  sessions. Codex general usage shows first in limits.
- Recent Mac builds add agent availability, notices and interface fixes.

### Fixed

- The updater extracts archives in a sandbox with size caps, streams
  downloads while verifying them, matches checksums exactly, and retries
  after a failed update instead of going quiet for a day. Claude token
  renewal is serialized, push registration is validated, and background
  notifications are queued instead of spawning a thread each.
- Task stop, run and the live terminal stay honest. Concurrent automation
  edits recover, canvas drag coordinates are stable, and scheduled sync
  stays coordinated.
- The CLI rejects contradictory flag pairs at parse time, the dead update
  flag is gone, budgets reject non-numbers, and unknown export formats
  error instead of silently emitting JSON. Wide characters no longer shift
  table columns.
- Usage parsing is more accurate across sources: unknown stays unknown,
  session identity no longer collapses, and reasoning figures are clamped.

## [1.0.4] - 2026-09-12

Chat opens with cached previews, iPad layouts make better use of available
space, and the Mac gains a browser beside chat and clearer workspace tools.

### Added

- A resizable browser beside chat on Mac, with Back, Forward, Reload and an
  option to open the page in your default browser. Web links in chat open
  beside the conversation by default; change this in settings if you prefer
  your usual browser. Local development links open on the Mac running the app.
- Files, Changes and History alongside Chat settings in the chat inspector.
- ECDSA P-256 SSH key generation, alongside the default Ed25519 option.
  On devices with Touch ID, an optional P-256 software key can require
  biometric access. These keys stay on that device and do not sync to the
  vault. This is Keychain access protection, not Secure Enclave signing.
- Dismiss update errors without disabling updates. When GitHub limits
  update checks, the app shows a retry time and pauses requests until the
  waiting period ends, including after restarting the app.

### Changed

- Recent chats prepare small, bounded previews when a project opens and
  when you navigate between conversations. Preloading does not fetch entire
  conversations or start an agent.
- Plan-limit and workspace cards on iPad adapt to the available width,
  returning to a single column in narrower windows. Device rows keep their
  spend value without the extra bar underneath.
- Tapping the connected computer in the iPad sidebar opens its device page.
  Disconnect is an explicit action there; choosing another computer switches
  the connection.
- The Mac Changes inspector puts Review all beside the change summary and
  Select all immediately above the files. Commit help explains selection,
  publishing and Auto commit. Large inline diffs show a bounded preview with
  a full-review action.
- Pull-request lists retain matching cached results while refreshing, with
  clearer filters and loading states. Detail pages and saved commands use
  more consistent typography and spacing.
- Mac devices are ordered by current device, online state and recent activity.
  Side-by-side connection and permission cards share a height.

### Fixed

- Scrolling near the start of a conversation no longer keeps fetching older
  pages while previously loaded messages remain hidden behind Show earlier.
- Inline diffs no longer use a lazy layout that can snap horizontal scrolling
  back. Browser resizing uses stable drag coordinates and avoids saving each
  mouse movement to preferences.
- Opening Chat from the project launcher shows the conversation overview,
  rather than reopening the last chat.
- Switching projects clears the previous pull-request detail. Account changes
  clear browser URLs and pull-request state, and the chat overview no longer
  exposes settings from the last conversation.
- SSH key creation rejects overlapping operations, preserves the chosen
  protection, and cleans up newly stored secrets if saving the key fails.

## [1.0.3] - 2026-09-12

Devices and Workspaces on the phone got a clearer layout, plan limits keep
Codex's general and secondary names after sync, and the Mac no longer freezes
when you flip through the sidebar with a chat open.

### Added

- Customize Workspaces on the phone, next to Customize Home. Drag Folders,
  Recent chats and All sessions into order, or switch any of them off. Three
  presets: folders first, chats first, sessions first. The choice is saved on
  this device, used on the Workspaces tab and on a host opened from Devices,
  and listed in search. Hosts stay above the arrangement.
- Skip this version on the update card, including after a download is ready.
  Automatic checks at launch and after reconnect honour the skip. Check for
  updates yourself to clear it and hear about that release again.

### Changed

- A host posts each plan window's scope with the reading. The phone and the
  dashboard then name Codex like the Mac: weekly (general) next to weekly
  (secondary). Posts without a scope still show the bare label.
- Insights on the phone always puts three equal panels in one row, and the
  same row on Chat, tasks, workflows and automations. Event counts use the
  same short form as tokens: 126k, 1.2M.
- Devices shows plan capacity as a trailing chip and a thin bar. No "Share
  of…" line under the title. This device ends the row with a You chip.
- Devices drops the Always-on host panel. Each row carries awake, asleep or
  remote-setup status. Always-on copy stays on the detail screen. Order is
  this device, then awake hosts by spend, then the rest by last active.
  Phones, tablets and this device hide the spend figure that used to read
  $0.00.
- On Legal, the Sync privacy card is written for the phone. Computers put
  aggregate counts on the account, this device reads them, and remote folders,
  terminals and agents stay encrypted between devices. The card lists what is
  on the account, what never leaves the computer, and what remote means.
- The update check compares the app marketing version and hostd. Mac and
  Windows send the bundle version. Newer is true when either lags the
  release. Omit the app version and only hostd is compared, as before.
- Clicking a folder always opens Launch. The folder row stays selected while
  Launch is up. Sessions only lights when a terminal is in front.
- Bypass permissions applies to agent launches as well as shells, on the Mac
  and on the phone.
- Switching branch with unsaved files open asks first: save and switch,
  discard and switch, or cancel. Discard reloads the buffers so a later save
  cannot write the old branch's text over the new one.
- Streaming chat markdown parses on a short cadence instead of once per
  token, and only http, https and mailto links stay tappable.

### Fixed

- iPads draw with the tablet symbol. Non-host rows always used the phone
  icon first.
- A large event count on Insights no longer spills out of its panel next to
  a short token figure.
- Leaving a terminal for Launch or Sessions no longer collapses the centre
  pane. The AppKit terminal is hidden for real, and Launch sits as a layout
  sibling of the terminal surface rather than inside a zero-height reader.
- Flipping through the sidebar with a chat open no longer freezes the Mac.
  A chat kept behind another screen stops measuring its transcript until it
  is front again. Pull requests do the same after a visit.
- An automation interval under a minute keeps its seconds through edit and
  save, instead of collapsing to a whole minute.
- Commit and push banners stay on the folder that produced them. One
  workspace's result no longer appears over another's panel.
- A chat approval with time left no longer looks expired while the live
  list is still loading.

## [1.0.2] - 2026-09-12

The composer reads the plan it runs on, access approvals explain themselves,
and Codex limits name the account week beside the model's own.

### Added

- A quota badge beside the Mac composer controls reads the agent this
  conversation runs on, such as 5h 34% and 7d 87%. Tapping it shows every
  window with reset times and a refresh. A chat on an agent with no reported
  quota shows no badge rather than somebody else's numbers.
- A turn clock in the composer and on the sidebar conversation rows shows
  how long the running turn has been going. Both read the same stamp, so
  the two never disagree.
- The SSH Hosts row collapses behind a chevron once folders or live
  sessions sit under it. It stays open by default and remembers the choice,
  and opening a folder expands the way to it.
- Servers show their distribution's own mark after connecting, replacing
  the invented initials.
- A todo card's priority can change after creation, from the inspector
  picker or the card menu. The task tools accept it on update as well as
  on create.
- Approving a device explains itself. The phone shows a sheet naming where
  the request went and what answers it, with copy buttons instead of
  retyped commands. On the command line, pending requests take a number, a
  key prefix, or a label, with --all for the whole queue.

### Changed

- On iPhone and iPad, a screen's figures each sit on their own card rather
  than sharing one strip, and every figure and section heading carries its
  own icon. Chat, tasks, workflows, automations, notes, insights and the
  today and this week totals on Home all read the same way now.
- Codex limits name whose allowance is whose. The composer badge shows
  the account allowance, and the popover lists all four windows as 5-hour
  (general), weekly (general), 5-hour (secondary) and weekly (secondary).
  The account week now survives a session that fell back to a model
  allowance instead of hiding behind it.
- OpenCode no longer estimates quota from local message costs against
  written-down ceilings. An account with no reported quota says so.
- On the phone, the Insights period strip is three panels instead of one
  card: tokens, events, and the models, harnesses and days behind the cut.
  They sit side by side where there is room and stack where there is not.
- Phone cloud import and setup offer DigitalOcean only, with a link to
  where the token lives, and the server guide links the referral URL with
  disclosure.
- Searching everything carries its own mark, leaving the plain magnifier
  to the field that filters the page.

### Fixed

- On iPad, the account picture and the tokenstat name stay in one row at the
  top of the sidebar, in the same place whether the window fills the screen
  or floats.
- The encrypted vault row, and the rename control on a device, are tall
  enough to hit comfortably. Both were under the size a finger is entitled
  to, and both were cramped with a pointer as well, so they grew on the Mac
  too.
- Installing an agent on a server works. A host started by systemd is handed
  no home directory, and everything it ran inherited that: a vendor's
  installer stopped with `HOME: parameter not set`, and a tool that did
  install read as missing afterwards, because `~/.local/bin` had been built
  from an empty string. The daemon now takes its home from the account
  itself, so installers, agents, git and ssh all have one.
- Another machine's folder offers its whole launcher again. Opening a remote
  folder after a local one never asked the owning machine what it could run,
  which left one shell tile and no way to install anything from the Mac. It
  now keeps asking until that machine answers, so connecting later fills the
  grid in rather than leaving it short.
- On the Mac, an empty conversation list sits in the middle of the pane, a
  new terminal opens at the size it keeps instead of redrawing once, and a
  conversation can be removed from its own menu.
- Tapping a machine in the phone sidebar connects to that machine. An
  approval wait no longer hands the dial to the remembered one, and the
  detail column lands on Workspaces first, so the waiting card and any
  error stay on screen.
- The composer and transcript hold still around a new chat. Trailing
  controls keep one shape, a fresh chat skips the wireframe it has nothing
  to fill with, sends never cover rows being read, and a double tap makes
  one conversation, not two.
- Cloud imports save again on every provider. The importer built refs the
  records reject, so DigitalOcean and AWS imports failed at save time.
- The phone chat composer shows one glass surface instead of two, so the
  pill no longer blooms bright over the bar.
- On iPad, windowed mode keeps the brand out of the traffic-light row,
  tabs keep their wordmark, and SSH shows by default instead of hiding as
  an opt-in.

## [1.0.1] - 2026-09-11

Small corrections on top of 1.0.0, most of them invisible.

### Added

- A machine that already has folders can get more from its device page: the
  folder picker and clone live there as well as in the empty state.
- Devices carries an auto-connect switch per machine. Off stops the app
  dialling on its own and leaves a live connection alone; only Disconnect
  drops it.

### Changed

- The Add this device, clone, and folder bottom bars follow the theme, as do
  the client search fields and menu separators.
- On the Mac, Today, Last 7 days, and Busiest are separate panels, like the
  phone's tiles.
- On a new Mac, Home opens on Balanced with the work first.

### Fixed

- A finished turn always releases the conversation, so a new message can no
  longer sit queued with sends doing nothing, and the app says why when a
  turn is still finishing.
- Setting up a server retries over a stale pairing file, trusts the new
  machine before checking it, and goes from the machine straight to
  a project.
- The Windows build and its tests are green again.
- A transcript the meter cannot reach reports an error instead of a zero
  usage figure.
- The host runs an existing login shell instead of assuming zsh, so the
  Shell tile works on machines that have no zsh. An installer that exits
  zero without delivering reads as a failure with its output.
- Disconnecting from a machine sticks: the peer sweep no longer re-dials it
  on the next pass. Removing a remote folder asks the owning machine
  instead of failing silently.
- Each machine's launcher list is its own, so a second machine shows its own
  tools, with a shell tile while its catalog loads.
- The screen viewer is not offered on headless Linux hosts.
- The CLI says how to approve a pending device in host access.

## [1.0.0] - 2026-09-08

A phone can now produce a working machine. Until this release tokenstat assumed
a computer already existed: install the desktop app, register a folder, and the
phone became a window onto it. Now somebody holding only an iPhone can end up
with a server that runs agents.

### Added

- **Set up a machine, from the phone.** Four doors: a server you already have,
  a machine at DigitalOcean or AWS, the Mac you work on, or none of them, which
  keeps working and is not a failure state. The server door connects over SSH
  with your own key, checks what is on the machine before writing anything,
  installs the host, signs it in, and comes back paired. You watch the whole
  install in a real terminal rather than behind a spinner.
- **The same install, to run yourself.** Handing an app an SSH key is a
  reasonable thing to decline for a server that matters. The command is on
  screen with a comment per flag, and it is also what the app offers when SSH
  cannot get through, which a bastion or a provider console will do.
- **A machine nobody is sitting at can let a device in.** Being on the account
  has never been the same as being allowed to open somebody's work, and on a
  server there is nobody at the keyboard to answer. Three ways now, all of them
  from the machine's own console: allow a device by name, grant the device that
  is installing it, or print a one-time code and type it into the app. The code
  never reaches tokenstat.ai, expires in fifteen minutes, works once, and is
  retired after five wrong guesses.
- **`tokenstat host` is a full console.** Status that reads in the order you
  debug in, start, stop, restart, logs, the devices allowed here, invites, an
  audit log of every grant, and an uninstall that never touches your folders.
  It says who agents run as at the top, because a root install gives every
  agent on that machine root.
- **The always-on host ships with the CLI** on macOS and Linux, and survives a
  logout on Linux instead of dying with the SSH session.
- **Choose a folder on a machine with no screen.** The machine answers what a
  directory holds, so a phone can pick a folder on a server the same way a Mac
  picks one in a panel. It can make a folder, and it can clone a repository
  onto a machine that has none, in a terminal that can be answered when git
  asks for a passphrase.
- **Empty screens now offer the thing that is missing** rather than describing
  the hole: no machine offers to set one up, a machine with no folders offers
  both ways to give it one, and a machine that is not answering says what to
  run on it when it is a server rather than telling you to wake a Mac.
- **Home is yours to arrange, on iPhone and iPad.** Drag the cards into the
  order you read them in, switch off the ones you never do, or start from one
  of three arrangements: Balanced, Work first, Usage first. A small preview
  shows what you are about to get. Every card can be off, and a clear Home is
  a real answer rather than an empty screen. The arrangement belongs to the
  device, so a phone and an iPad can be different, and Done applies it in one
  go while Cancel really cancels. Reordering also works from VoiceOver, not
  only by dragging. The greeting and anything about your account or your
  connection stay where they are: hiding Activity must not hide "you are
  offline".
- **A message is sent once, even when the answer goes missing.** A machine
  that takes a message now keeps a receipt for it, so pressing Send again
  after a connection that went quiet gets you the conversation rather than a
  second agent run on the same words. When that happens the message goes back
  in the field with a line saying the machine did not answer and that sending
  again is safe, and the app asks the machine what became of it. The machine
  has to be on this version for the guarantee; an older one behaves as it did,
  and the app does not repeat a send to one.
- **Half-written messages are kept.** What is in a chat's message field stays
  with that conversation: leave it, open another thread, quit the app, and it
  is there when you come back, with the files you attached to it. A list marks
  the conversations holding words you have not sent. Sending a message keeps
  the words until the machine has taken them, so a refusal puts them back
  instead of losing them. They are kept on this device only, and if a write
  ever fails the field says so rather than claiming it saved.
- **Opened conversations are kept on this device, encrypted.** Open one again
  with no connection and it reads from the saved copy, which says when it was
  saved and what it does not contain. Pin a folder or a conversation to Home
  to keep it close, on the desktop Home as well as the phone. Saved copies
  never leave the machine, a damaged store is quarantined rather than deleted,
  and removing a saved copy clears its history everywhere.
- **Search your saved work, and the machines that are awake.** One search
  covers the conversations on this device and asks the hosts that are up, then
  merges the answers with live results first. History is shared across
  windows, and a result that cannot be opened says so instead of dropping the
  list.
- **Hand work to another device.** Start on one, carry on on the other: the
  draft, the files and the place in the transcript move across, and an import
  whose files are gone says so instead of guessing.
- **A message queued offline is sent when the machine is back.** The send
  keeps its files, its place and its review state through a crash, a reconnect
  or a quit, and repeating it is safe: the machine answers from the receipt
  instead of running the agent twice. The first page of a long conversation
  reloads once after upgrading, because transcript positions changed format.
- **The update finds the computers too.** Devices shows the release a paired
  host runs. A host downloads its own update, proves the new binaries run, and
  restarts when nothing it owns is running. Otherwise it waits and says what
  is in the way, and you can insist, having been told what insisting ends.
- **Assistants can find their way around.** The MCP server lists workspaces
  and manages tasks and notes, so an agent working through it sees the same
  workplace a person does.
- **New dashboards on macOS and iOS.** Usage, activity and rankings read the
  same on both, with accessible tables and a refreshed look.

### Changed

- The getting-started card no longer says the product starts on a computer,
  because it no longer does.
- Devices leads with setting a machine up rather than listing the ones that
  already exist.
- The app icon is new: layered glass with the mark over dark and light
  grounds.
- Home tells a machine that is offline apart from one that is asleep, and plan
  cards load only while they are on screen.

### Fixed

- Deleting a local conversation from the Mac sidebar while a remote folder is
  open now uses the local machine. Host recovery notices also keep their order
  when several calls finish together, so a healthy helper cannot leave a stale
  reconnect warning behind.
- Remembered conversations now belong to their account, machine and folder.
  Separate windows preserve each other's recent selections; old unscoped
  selections are not assigned to whichever account signs in next.

- **Cursor chats work.** A Cursor turn used to fill the transcript with rows
  called HookAdditionalContexts and GetMcpTools, none of which ever finished,
  while every shell command it tried came back refused without saying so and
  its answer arrived two or three times over. Tool rows now carry the name of
  the tool that ran, its output, and its verdict; a file it changes shows the
  red and green lines; each message appears once, including when the CLI loses
  its connection and says the whole turn again; and the conversation carries
  over between messages instead of starting again each time. When Cursor
  itself gives up, the chat says so in a sentence instead of showing you
  `RetriableError: [resource_exhausted] Error` as though the agent had
  replied it.
- A chat that has been open for a while no longer stops responding. Two causes,
  both of them a message arriving several times a second into a transcript in
  the middle of laying itself out. The local helper told the window it was
  healthy after every call it answered, from whatever thread had answered one;
  it reports once per change now, on the thread that draws. And the message
  field told the window its height might have changed on every update, whether
  or not a word had been typed, which made the conversation beside it measure
  every message it was holding. It says so when the draft or the width
  actually changes.
- The message field no longer answers its own writes. Putting the draft and
  the caret back where the app said they were made the field report that same
  position as news, mid-draw, which asked for another draw. It is quiet while
  it is being set, and it reports a caret only when the caret actually moved.
- Navigation, chat rendering and remote sessions are steadier on iPhone and
  iPad. Saved places stop retrying after you have moved on, search preparation
  stays with its own screen, and recent chats load against the destination
  they were opened for.
- A new account with no handle yet can finish setting up: the setup gate no
  longer reads it as signed out. Setup doors also stay quiet about failures
  until one is entered, then offer a retry or a sign-in card instead of a dead
  button. Relay use is metered by what it was for, so a pooled channel reused
  for chat no longer bills chat bytes to the terminal.

## [0.9.2] - 2026-09-08

Three ways a chat could stop working: a tool that never finished, a transcript
that stopped responding behind it, and a notification tap that closed the app.

### Fixed

- A Claude tool call ends when its result arrives. Bash and the rest used to
  stay marked Running, with an indicator that never stopped, for the rest of
  the conversation.
- A chat with several tools running no longer stops responding. Every running
  row turned its own indicator, and a transcript full of them spent all its
  time laying itself out again instead of drawing. One row turns now and the
  rest say Running in words, so however many the computer reports, the
  conversation stays usable.
- Tapping a chat notification on iPhone and iPad no longer closes the app.
  0.9.1 fixed one cause of that. This is the other one, and it closed the app
  every time.
- A notification for a conversation or a terminal that is no longer there
  lands on Workspaces instead of doing nothing at all. It also stops trying
  after a minute, rather than dialling the computer again on every later
  visit to that screen.
- A long reply is lighter to stream on both the Mac and the phone. The turn
  being written used to push the rest of the conversation out of the store
  that keeps finished messages ready to draw, so scrolling back through a
  long chat had to rebuild what it passed.

## [0.9.1] - 2026-09-08

Chat on the phone catches up with the Mac: sends that queue, notifications
that open the work, folder history, and a composer that stays on the
transcript.

### Added

- Tapping a notification opens the work that needs you. A terminal waiting
  on a permission prompt opens that session. Otherwise the chat that
  finished, or is waiting, opens. On a Mac it brings the window forward.
  On iPhone and iPad it opens over the app, unless that conversation is
  already on screen, in which case the same window stays.
- Send while a turn is still running queues the next message. A compact
  strip above the composer says it is waiting to send after this turn.
  The next message can be edited or removed there, and Send now stops
  the current turn so that message goes out next. Two or more waiting
  messages open from View pending, so the list does not cover the
  transcript.
- A folder on iPhone and iPad has History, the same previous-commit list
  the Mac inspector already showed. A folder that is not a git repository,
  or one that has no commits yet, gets a drawn empty state instead of a
  blank list.
- Sessions on iPhone has the branch picker and the bypass switch the Mac
  already shows. A launch from the phone can skip permission prompts the
  same way.

### Changed

- Opening a conversation on iPhone hides the tab bar, so the composer sits
  on the transcript. Coming back to the list brings the bar back. The chat
  list and the other folder sections keep the bar throughout.
- The composer floats on the same glass as the tab bar, including the
  home-indicator edge, so the lower end is not a grey strip.
- Sending a chat message on iPhone hides the keyboard and jumps to the
  latest turn, so the reply is not sitting above a closed keyboard.
- Jump to latest, Following and Follow share one compact themed capsule
  with a down arrow, sitting on the transcript. Following is no longer
  a grey pill.
- A file the agent edits is one card named after the file, not an Edit
  tool row plus a second copy of the same patch. A later change of that
  file in the same turn is marked 2nd change.
- Account, This device, opens with Notifications. The switch used to sit
  under the cache, below the fold on a phone.
- The end-to-end note on Workspaces is a glass divider between the hosts
  and the chats, not a second device card. The keys are still a tap away.

### Fixed

- Tapping a chat notification on iPhone no longer closes the app. A missing
  host or an empty recents list lands on Workspaces.
- A sent chat prompt is on the transcript as soon as it is sent, including
  when the conversation is just opening. It used to appear only after
  leaving the composer and coming back.
- A grok chat in Plan can spawn a subagent. The call came back as
  cancelled even after you had allowed it, so the agent stopped exploring
  instead of reading the project. Plan still blocks edits.

## [0.9.0] - 2026-09-07

Chat can carry files, Account splits into panes, the vault unlocks with Touch
ID or Face ID, and a connected computer shows which path it took, direct or
relayed.

### Added

- Attach a file to a conversation. Ask an agent to send, show, or present
  something and it puts the file in this thread. An agent with a mail or bot
  tool used to reach for that instead. On the phone, tap a file to open it:
  video and audio play, text, source and PDF render, images show, and the
  viewer's own share sheet carries Save to Files, AirDrop and the rest.
- Files over 1 MiB wait for Download. Smaller ones arrive on their own. A
  device-local cache holds what you have already fetched, with a size cap and
  an idle retention you can change. Purging it clears the lot, and a download
  already in flight cannot put those bytes back. A file the computer refuses
  for good, because it is too large to transfer or is no longer there, says so
  instead of offering a retry that cannot work. The setting is named tokenstat
  cache. Chat files are what it holds so far.
- Account settings split into panes. On the Mac: Account, Plan limits, and
  This Mac. On the phone: Account, This device, and Legal. Deleting the
  account sits at the end of Account, behind its own rule. It used to sit
  among the legal documents.
- Account shows this device's own direct and relayed traffic, counted since
  tokenstat started, separate from the account relay allowance.
- Workspaces and the device page show which path this phone took to the
  computer, direct or through the encrypted relay. The screen viewer already
  did.
- The phone composer reads as glass, with the conversation moving under it.
  Send appears when there is something to send instead of sitting greyed out,
  and a toggle at the top right grows the box for a longer message.
- The combined agent, model, and effort picker stays open while you change
  those settings. It shows what is selected, and the phone's targets are
  larger.
- Touch ID on the Mac and Face ID or Touch ID on the phone can unlock the
  vault. The sheet opens straight into it when this device has a saved
  password, without showing the password form first. The password remains the
  fallback, and a changed biometric set forgets the saved one.
- Relayed traffic shares one allowance: 100 MiB on Free, 1 GiB on Supporter,
  5 GiB on Patron, and 20 GiB on Legend, covering today and the previous 29
  UTC days. Direct connections do not count. Each day the oldest day leaves
  the window, so there is no monthly reset.

### Fixed

- Downloading one attachment no longer rebuilds every card in the transcript.
- A downloaded chat file on the phone opens, instead of reporting that the
  file name is invalid.
- A few-megabyte chat file failed to download over the relay, while the same
  file arrived over a direct connection. The tunnel waits for the socket now
  instead of dropping the burst.
- Recent chats on the phone dropped a thread you had just used when many
  conversations were unread. The three newest sit at the top, then five more
  by what needs a look.
- The expand control at the top right of the phone composer had no glyph.
- A phone chat had no way to put the keyboard away once it was open, so the
  transcript could not grow. Drag the conversation, tap it, or tap the
  keyboard button above the field. That button is there only while the
  keyboard is up.
- Full screen on a Mac watching another Mac did nothing. The viewer is its own
  window now, so the expand control fills the display.
- A Mac asking another Mac for the screen or for folders never brought up a
  permission prompt on the host. The request opens as a sheet, the Mac sidebar
  asks when a host refuses the work, and the screen viewer asks the moment a
  connection is refused. It used to wait for a second press. Approving a
  screen grant also asks macOS for Screen Recording, and for Accessibility
  when control is included.
- On older macOS the connecting spinner was a bar that travelled across the
  screen. It stays circular. The chat composer on those versions packed agent,
  pills and send against the trailing edge with a gap after attach, and keeps
  those controls next to attach.
- A long conversation keeps a fixed window of rows and slides it to
  earlier turns, instead of growing the stack until layout stalls. On a
  Mac, a message is selectable once the pointer is on it.
- Edit and tool rows keep +/− on the right, next to the time and the
  button. A short path used to leave the counts after the name, and a long
  one shoved them against the button.
- Last sync on Account sits with its time and Sync now on one row, at
  the same size as the rest of the card. It used to be a large title
  stretched across the panel.
- An account with no photo shows initials from the name, the same filled
  bubble the phone already draws. The picture still shows when one is
  uploaded.

## [0.8.3] - 2026-09-05

The model picker has a search, chat follows a turn started on another device,
and notifications wait until you have looked away.

### Added

- Type to filter the model list. An agent CLI can offer forty models or more,
  and "meta 1.3" finds meta/muse-spark-1.3. Agent, model and effort share one
  panel, each section showing what it is set to. Lists under ten entries stay
  a plain menu.
- A Refresh sits beside the models. The list comes from the agent's own CLI
  and is held for ten minutes, so a provider you added an API key for a minute
  ago was missing until that expired. Refresh reads the CLI again. Short
  lists keep Refresh inside the menu.
- Codex models. A Codex chat had no model picker, so it ran only the model set
  in its own config file.
- Muse backend in chat, automations, and transcripts. Automations run it
  bypass-only. Plan-mode chat drops the bypass flag and turns off its write
  and shell tools.
- Quick section tabs in the agent/model/effort picker. Agent, Model, and
  Effort read as separate settings before any scrolling.
- Setup guidance for Remote Reach. The phone shows an empty state and a
  recovery card when a Mac never registered for remote reach, with the exact
  steps and a retry. Mac machine settings carry the same switch as a compact
  preference with status text.

### Fixed

- Notifications hold off while you are watching. A turn that ended in the
  conversation on screen still posted a banner and buzzed your phone. Now both
  wait for another app to be in front, the window to be away, or the keyboard
  to go untouched for a while. A phone driving a chat on a desktop no longer
  notifies itself. Watching one conversation from a Mac and a phone holds a
  lease per watcher, so leaving on one device no longer drops the other, and
  iPhone and iPad suppress their own banner for the open chat, same as the
  Mac.
- An open conversation keeps reading its events. It polls every 2 seconds
  while idle and every 400 ms once work appears, so a turn started on another
  device appears with no tap. A background hiccup no longer pops an error
  banner on an idle screen.
- Chat scroll corrections run after layout and combine pending corrections. Image previews keep their frame while decoding and when scrolled
  back into view, instead of collapsing and growing during row placement.
- Live follow holds the end while a reply streams and keeps pinning through
  late resizes from diffs and images. Opening a long chat still settles on
  the end. Sending a message locks follow until a scroll of your own leaves;
  estimate shifts no longer park the transcript behind Jump to latest.
- Scrolling a long transcript no longer stalls the app to a force-quit. The
  transcript builds a bounded window of rows with a control to reveal earlier
  ones, an open diff draws as one text instead of hundreds of rows, and hover
  stays off mid-fling. Fast scrolls stay responsive on conversations of any
  size.
- Tool rows classify shell intent by program name, so quoted commands land
  on the right card and `echo "a > b"` stays Shell. Repo-relative paths
  resolve, multi-file edits name each file, and a cancelled command closes
  as failed. Muse task starts survive replay order. Muse todo answers read
  as "4 todos (revision 2)" instead of raw JSON, and a failed one fails its
  card.
- Handing a long conversation to another agent keeps early turns. The inline
  summary is unchanged; when turns fall out of it, the new agent gets the
  path to the full history beside it and reads further only when needed.
- Model lists parse the Codex answer by id, reap a hung list command with
  its process group, keep provider-qualified ids visible, and share one run
  across Refresh taps. Picker Enter stays inside the visible filter and
  prefers the exact label, so a typed model id no longer selects the Agent
  row. A stale Effort filter clears when the new agent has no Effort
  section.
- A new automation starts on an agent. It opened on Shell, and a shell command
  belongs in the prompt field. Shell is still in the picker, at the end.
- A phone that cannot reach a computer names the fix. It showed the
  transport's own words, "no direct address" and "no_such_peer". Usually that
  computer has never had "Reach devices from anywhere" turned on, so the relay
  has never been told where it is. The recovery card now shows only for that
  never registered case. Timeouts and wakeups get a retry card instead.
- The vault is password-only. No identity-encrypted copy of the key sits on
  the server or on disk, and the app asks for the password again after a
  host restart. Password change and recovery rotation replace the key, both
  wraps, and every enrollment in one step. Recovery rotation needs Supporter
  or higher, like the rest of vault sync.
- A remote machine cannot be talked into reaching a third one: forwarding
  sent over a peer's own connection is refused at the door. Screen and
  terminal streams re-check permission for as long as they run, so taking
  access away ends a live stream, and vault rollbacks are refused.
- Android private keys live in the Android Keystore. Each key is verified
  before its plaintext copy is removed, one bad entry no longer blocks the
  rest, and a wrong vault password leaves the dialog open for another try.
- Windows model Refresh reports a host failure in a banner instead of
  crashing. Old hosts answer from cache.
- On pull requests, the art on the connect card is centred. Choosing which
  repositories tokenstat may open also stays on that screen after you connect.
  It used to vanish as soon as one repository worked, which left the Account
  screen as the only way back to it.

## [0.8.2] - 2026-09-04

Chat on the Mac keeps up with the conversation, and a terminal you come back
to draws what is on it.

### Added

- Claude's higher effort levels, xhigh and max, are on the picker. Opus at max
  effort is now a conversation you can start.
- Windows and Android previews catch up with the Mac. Both open the year at a
  glance from one call, where they used to rebuild it from a report. Windows
  grows a diff viewer and a transcript that appends a turn without redrawing
  the thread. Android grows the Chat and Pull requests sections, and keeps a
  conversation current while you watch it. Each one hides what the computer it
  is paired with is too old to answer, so an old pairing says so up front and
  no longer fails at the tap.

### Fixed

- A long conversation no longer hitches or freezes. Scrolling a turn full of
  tool output stays smooth, a streaming reply stops rebuilding the thread on
  every frame, and a shell command that ran to megabytes is split once, not on
  every redraw. A tool that answers in one long line, which is every tool
  that answers in JSON, no longer freezes the thread: a web search result
  arrived as a single forty-kilobyte line and was laid out in full on every
  pass the transcript made over it. Output is cut to what a row draws, with
  the whole of it still on the clipboard.
- Following a live turn stays out of your way. It holds the end while the reply
  grows, lets go when you scroll back, and stops yanking the thread on
  tool-heavy turns. A pill reads Following, Follow or Jump, and takes you to
  the end.
- A whole reply can be selected in one sweep, and copy appears on the card you
  are pointing at, with a tick where you pressed it.
- A tool row reads as what it did: the verb, the file, and how many lines
  moved. Small diffs open on their own, and one that is still arriving keeps
  opening as it grows, until you open or close it by hand.
- Sending an image with nothing typed works, and the image stays in the
  transcript as a row of its own. It used to disappear into a turn with no
  visible content.
- A conversation loaded to its first message says Start of chat. It used to
  read as stuck part way through history.
- The sidebar marks the conversation you are in, and clears that mark when you
  leave. Picking Notes, Home or a server used to leave the old chat lit beside
  the row you had chosen.
- A terminal you navigate away from and come back to repaints. It could show a
  stale or half-drawn screen, and a full-screen program kept the old window
  size until you typed something.
- Characters that SSH drew ahead of the far end no longer freeze on screen when
  you return to a session. A guess that has gone unconfirmed is withdrawn, and
  the far end draws the line.
- A terminal nobody can see is left at the size it had. Hidden sessions were
  being resized, which could collapse one until input revived it.
- The list of agents and their models answers immediately. One agent whose
  command hung held it up for seconds at a time, every minute, and a failed
  check keeps the models it found last time.

## [0.8.1] - 2026-09-03

A hotfix for agents that would not start from chat.

### Fixed

- An agent launched from a conversation is found the same way the launcher
  finds it: your PATH, then your login shell's PATH, then the places a harness
  installs itself into. The helper runs from launchd and inherits none of that,
  so an agent the launcher listed as installed could still fail to start with a
  short PATH for an error. Chat, automations and workflows all spawned the same
  way and are all fixed.
- Node version manager directories and the usual install locations for a few
  more agents are searched too, so a tool installed under a Node version or in
  its own directory is picked up without being pointed at.
- The first conversation on a new machine starts in execute rather than plan.
  Once you have chosen a mode, your choice is what comes back.

## [0.8.0] - 2026-09-02

Chat comes to the Mac, along with the pull requests around a folder and the
branches and files they touch.

### Added

- Every workspace has conversations. Choose the agent and the mode before the
  first turn, and the conversation still has them when you come back to it days
  later. The transcript draws tool calls, diffs and markdown instead of pasting
  them in as text, each tool carrying how long it took and whether it failed,
  and a meter says what the conversation has spent.
- A long conversation opens on the latest turn with history behind it, and holds
  your place while older messages load in above.
- A tool that needs permission stops the turn and asks in place, showing what it
  wants to do. Nothing runs on an answer you did not give, and a request nobody
  answers expires. You can see what an agent is allowed to do before you choose
  it.
- Personas: a name, a brief, and a face. A persona is yours, not one chat's, so
  you can give a workspace a default one, reuse it across folders, or have none.
  The face is a small physical character, so it leans, lands and follows through
  as the conversation moves, and it finds something to do while a long turn
  runs rather than holding a pose.
- Drop or paste files anywhere in a conversation, or attach them from the
  composer. Images go to the backends that take them natively.
- Hand a conversation to another agent with its working context intact. The
  transcript records the handoff.
- The Mac says when a conversation needs an answer and when a turn has finished.
  Those notifications are local. Nothing about the folder, the prompt or the
  command leaves the machine.
- Pull requests are a workspace of their own. Connect GitHub or GitHub
  Enterprise, choose the repositories you care about, then read changes, checks
  and conversation, and approve, request changes, merge, or check the branch out
  without leaving the app.
- An SSH session suggests paths on the far machine, your saved commands, and
  where recent sessions were working, while you type. It keeps them in memory
  only. Nothing is run to produce them and no password is kept.
- Muse, Devin CLI, Kimi Code and Qwen Code usage now appears in your reports,
  each under the tool's own mark. Devin CLI, Kimi Code and Qwen Code are on the
  launcher as well, so you start them where you start the others.
- Recent conversations sit above folders on iPhone and iPad, with their last
  activity and a per-device unread mark, and open straight into the thread.
- A phone reconnects on its own to the computer you were last on: when the app
  opens, when that machine wakes, and when you come back to it. Every host
  card carries the switch, so a computer you would rather dial by hand stays
  that way.
- Patron and Legend are available monthly as well as yearly.

### Changed

- Reports and background scanning no longer wait on each other, and scanning
  takes what the machine has. An older Mac stays responsive while a newer one
  finishes sooner.
- Sheets across the app look like each other: headers line up, colours match,
  and there is room around what they are asking.
- Committing and pushing say what happened in words. You no longer get the
  command's own output to read.
- Antigravity's CLI and IDE count as one tool in your reports, where they used
  to be two.
- Scrolling with a terminal open no longer searches the whole window on every
  wheel tick.

### Fixed

- Text fields are on the app's own surface again. Sixteen had reverted to the
  platform bezel, which on a dark panel is a flat grey that matches nothing else
  in the app.
- Entering or leaving full screen from the traffic lights no longer aborts the
  app on the newest macOS.
- The paywall no longer promises "Switch at next renewal" for a plan change
  Apple charges on the spot, and it offers a free trial only to people Apple
  will actually give one to.
- A branch name shaped like a command-line option is refused rather than passed
  to git.
- The pinned day stays on screen while a refresh or a sync reloads its numbers,
  instead of emptying to a placeholder and filling back in.
- Install on Windows runs a command Windows can run. Every tile offered the
  same installer everywhere, and on Windows thirteen of them were a `curl`
  pipeline into a shell that is not there, so the button could only fail. Each
  tool now carries its own Windows installer, taken from the vendor's own
  script, and the two with none say so by offering no button rather than a
  broken one.

## [0.7.2] - 2026-08-28

### Added

- An account with nothing on it says what to do next. Home draws a numbered
  rail instead of an empty grid: on the Mac the first step arrives done, because
  you are looking at the app, and the rest is a scan and an optional account.
  On the phone it is signing in, already done, and adding a computer. Under it,
  the shape of the heatmap that is coming.

### Changed

- Signing in from the Mac opens the approval on its own, in a sheet over the
  app, rather than dropping you into the whole website to press one button.
- The phone's empty screens offer a way to the first step instead of only
  confirming there is nothing there.

### Fixed

- The App Review demo account can open a workspace, not only watch a screen.

## [0.7.1] - 2026-08-27

### Added

- A device can ask for screen access from its own screen, and the computer it
  asked says so: a toast with a way to the question while the app is open, a
  notification carrying the answers when it is not, and a card in Devices for
  whoever let either go. View only and Full access are separate answers, and
  either can be taken back afterwards. Request access used to send a
  notification that could not carry which device was asking and never reached a
  Mac at all, so nothing happened and the switch was hard to find.
- Watching a screen over a direct connection now looks far better. A LAN or
  router-mapped link is your own bandwidth, so the picture is wider, sharper
  and keyframed twice as often on it, where the relay stays exactly as frugal
  as before. A Quality menu in the viewer picks between automatic, sharp,
  smooth and data saver, and changing it never interrupts the picture.
- On a phone, a computer that has not answered yet shows what it is waiting on
  and connects on its own the moment somebody approves it, rather than leaving
  a screen that never changes.
- Reaching another of your computers across the same network now asks for the
  Local Network permission it needs. Without it iOS refused every direct dial
  silently and every session fell back to the relay, which is slower and
  further away than the machine in the next room.
- A computer now lets each device open its work by name. Signing in on a new
  phone no longer reaches the folders, files, terminals and agents on every
  machine on the account: that is a separate yes, given on the computer being
  asked. **Devices you already use will ask again after this update**, once
  each, from a screen with a Request access button on it. Pairing a device by
  typing its code still grants it in the same step, because that already is
  somebody saying yes to one device by name.
- Workspaces has a Chat section under Sessions, on the Mac and on the phone.
  It is empty and says so: a friendlier way to talk to the agents in a folder
  is coming, and this is where it will be.

### Changed

- Open work and View screen on a device now read as the buttons they are, with
  a glyph and a surface of their own instead of plain text and a chevron.
- Devices lists everything still waiting on you in one place, and one card
  there now covers all three permissions a device can hold: workspaces,
  watching the screen, and driving it.
- Syncing refreshes the numbers it just changed. The heatmap, the day under
  the pointer and the pinned day all re-read, where they used to keep pre-sync
  figures for up to ten minutes.

## [0.7.0] - 2026-08-27

### Fixed

- Turning on control while watching a remote desktop no longer drops the
  session. Control is now handed over on the stream that is already running,
  so the picture never stops, where it used to close the stream and open a new
  one. Those two raced each other: one screen session is allowed at a time, and
  the new one usually arrived before the old one had finished closing, so it
  was refused and the app spent the next half minute reconnecting.
- The relay understands the same handover, so a device reopening the same
  desktop takes over from itself instead of being turned away. A second
  desktop on one account is still one too many, and says so.
- A screen session that a viewer left without closing frees up in seconds
  rather than in up to a minute.
- Dragging a window, or dragging to select text, follows the pointer instead
  of jumping to its new place when the button comes up.
- Input arrives in the order it was made. A fast drag could previously deliver
  a movement after the release that ended it, leaving the far end holding a
  button down.
- A phone coming back to the foreground reconnects to the relay when it finds
  it has fallen off, instead of looking connected while every call to it says
  the machine is not there.
- Reaching a machine no longer waits on a local network address that has
  stopped answering. The address is remembered from the network it worked on,
  and off that network it was tried first on every call.

## [0.6.9] - 2026-08-26

Everything since 0.6.8, which is the last release anybody received.

### New

- SSH from the Mac, the iPhone and the iPad, as a place in the sidebar rather
  than a panel over Devices. Hosts, keys, snippets and trusted servers are
  sections you navigate to, folders nest under Hosts, the list gets the whole
  window and the editor opens beside it. Leaving for Home and coming back keeps
  you where you were, and the rest of the app stays usable throughout.
- A saved server carries what it needs to connect: which key to use, which
  server to reach it through, a starting directory, environment variables, a
  keepalive, and a colour and folder to find it by. Snippets can ask for
  `{{values}}` when they run, so one snippet covers every server.
- Import servers from `~/.ssh/config`, from AWS and from DigitalOcean.
  tokenstat reads that file and never writes to it, and shows what it found
  before saving anything.
- Credentials live in an encrypted vault that can follow the account. Setting
  one up takes the servers, folders, keys and snippets already saved on this
  device with it, syncing runs both ways, and Sync now says when it last ran.
  It is one quiet row above the server list, saying how many records it holds.
  Setting it up, replacing the recovery code and deleting it are each one click
  from there, and each has room to say what it costs. Recovery is confirmed in
  two steps: the code is on screen to be written down, then off screen while it
  is typed back, so confirming cannot be done by reading. Deleting the vault on
  one device removes it from every other one, rather than leaving a second
  device offering to change the password of a vault that is gone.
- The vault is a Supporter feature and says so as a plan rather than as a locked
  door. On Free the row reads "not syncing", the screen explains that your
  servers and keys are saved on this device and work exactly as they do now, and
  the button on it opens plans instead of doing nothing. A vault that outlives
  the plan that made it stays readable and says out loud that it has stopped
  receiving changes.
- Trusted servers are listed with their fingerprints and any of them can be
  forgotten, so a key that changed can be confirmed again rather than quietly
  accepted. A key shows its own fingerprint, and its public half can be copied
  in one press for pasting into a server's authorized_keys. On iPhone and iPad
  a long press on a key or a snippet offers edit, copy, run on connect and
  delete.
- SSH typing appears as it is typed rather than a round trip later. A character
  is drawn locally and replaced by the server's own echo when it arrives, which
  makes a shell on the other side of the world feel like one in the next room.
  Nothing is drawn until the line has proved that it echoes, so a password
  prompt never shows a character of a password.
- Share this Mac's screen with another Apple device on the account. Switch
  displays, send the system audio, copy both ways, and send a file without
  leaving the session. macOS is asked for Screen Recording and Accessibility at
  the moment you turn view or control on, with the prompt that names tokenstat,
  and the card says which permissions are granted and that the app has to be
  open for its screen to be shared.
- Control that screen from an iPhone or iPad. One finger moves the pointer, tap
  clicks, two fingers tap for a right click and drag to scroll, long press then
  drag holds the button down, and pinch zooms in. A row of keys over the
  keyboard sends escape, tab, the arrows and sticky ctrl, opt, cmd and shift,
  and a pull on the bottom edge brings that row back over a full-screen
  picture. Driving a desktop runs at sixty pictures a second and every pointer
  move is delivered as it happens, on the same bandwidth a session watched from
  an armchair costs.
- Notes get an inspector on the Mac, so a note written on a phone can be read
  and edited on the computer instead of only on the device it was typed on.
  Deleting one asks first, and clearing the title keeps the edits made in the
  same visit rather than refusing the whole save.
- Opening a computer, from its device page or from Workspaces, shows what it is
  doing: power, CPU and memory read over the tunnel and not uploaded with
  usage, with open work and view screen beside them. On the Mac, a workspace
  that lives on another machine offers that machine's screen without a trip to
  Devices.
- A preview Windows desktop app. Its development build installs for the current
  user, adds a Start Menu shortcut, and exercises the update path while the
  platform matures outside stable GitHub Releases.
- A preview Android client. Pair it to an account the way the iPhone does, then
  use this Mac from the phone: terminals, folders, and the rest of the remote
  surface. Android SSH gains search, folders on saved servers, port and
  starting directory on the add form, and a snippet editor with room for a real
  command.
- Install the host as a service on a machine that has no desktop session, so it
  answers after a reboot the same way Always-on host does on a Mac mini.
- Every control is the app's purple. Switches, pickers, focus rings, selection
  and prominent buttons were system blue everywhere except eight hand-picked
  places.
- The app is set in its own typefaces, the same two the website uses. Manrope
  for everything you read as language, and JetBrains Mono for terminals, code,
  commands and model identifiers, where a lowercase l and a digit 1 have to be
  different pictures. Both are bundled, so a Mac and an iPhone showing the same
  screen now show the same screen. Sizes are unchanged and all of it still
  scales with your text size setting.

### Fixed

- A long session no longer fails with "Too many open files". The app asked the
  system for a fraction of the descriptors it is allowed, and the first thing
  to lose the race reported it as a problem with a file. Connections to another
  machine are also closed once they have been idle for a minute, rather than
  being held for as long as the app is open.
- The app no longer reports "unknown method" when this machine's background
  helper is older than the app. It checks the helper on launch, replaces it,
  and says something a person can act on if it cannot.
- Opening the Mac app on a recent macOS beta no longer aborts while the window
  is first laid out. The splash used to animate the split view in, and AppKit
  refused the extra constraint pass.

## [0.6.8] - 2026-08-21

### New

- An agent that stops to ask you something can say so. Turn notifications on
  in Account and a question waiting in a terminal reaches you the way a
  finished run does, and it takes itself back when you open that terminal.

### Fixed

- A live session's tokens and cost are counted once per request. A harness
  that rewrites a request as it streams was being added up chunk by chunk, so
  a session read about twice what the tool itself reports.
- The context bar stays empty for a tool that only records a session running
  total, rather than filling to hundreds of percent. Tokens and cost for those
  sessions are unaffected.
- A terminal no longer repaints and loses its scroll position when a notice
  appears. The live notices float over the bottom of the terminal instead of
  taking height from it, each one fades on its own rather than waiting to be
  clicked away, and the paused notice waits until output has genuinely
  stalled.
- "Needs attention" goes away when the question does. It used to sit there
  until the agent printed enough to push the prompt out of view, and opening
  the session now clears it as well.
- The plans screen no longer shows an error about a purchase nobody made,
  left behind by a transaction the App Store re-sent while the phone was
  offline or signed out.
- One Mac going to sleep no longer freezes another. Calls to a machine that
  has stopped answering used to take every connection the app had, so
  terminals stopped drawing and screens stopped filling until they gave up.
  They now have a share of their own and a time limit, and an unreachable
  machine is reported as unreachable instead of as silence.
- The tasks list arrives when the count does. The board no longer waits behind
  a report, a sync, or another machine asking this one for a report.
- A workflow no longer announces every step it takes on the way. It tells you
  how it went when it is done, once, on this Mac and on your phone.

## [0.6.7] - 2026-08-20

### New

- Four more tools are read straight off disk: Pi, Hermes Agent, Kilo Code and
  the DeepSeek Harness. Each one is counted as its own tool, so a machine
  running Kilo Code and OpenCode side by side sees two rows rather than one.
- Tell me when a run finishes. The Mac watches its own automations and
  workflows and says so when one ends, fails, or stops to ask a question. It is
  off until you turn it on, in Account, and nothing about the run leaves the
  machine. iPhone and iPad carry the same switch, which starts arriving once
  notifications are switched on for your account.

### Fixed

- Usage from a tool that keeps a SQLite database is picked up on the next scan
  instead of waiting for that database to be tidied up, which could be hours.
  This was quietly losing recent work for OpenCode, Cline, Copilot CLI and Zed.
- A machine is only called unreachable when it was answering and stopped, and
  the card names which one. A phone or tablet paired to the account no longer
  reports a computer as unreachable, and a machine that is simply off is left
  to the Machines screen to say so.
- Stop and close takes the session off screen at once rather than waiting on
  the computer to answer.
- A full-screen agent no longer swallows the window's own clicks, so a
  confirmation dialog flashes and the window keeps answering.
- The phone's terminal keys no longer cover the last lines of output, and notes
  are not pressed against the field above them.

## [0.6.6] - 2026-08-19

### New

- A left sidebar on iPad when a keyboard is attached, drawing the same folder
  tree the Mac does, with keyboard shortcuts and pointer-density spacing.
- Notes get their own screen on the client, per folder, and a folder's note
  count now shows in its summary.
- One model for what the app believes about the network. Connection trouble is
  reported once, in one place, instead of once per subsystem, and a call fails
  fast when the device is known to be offline.

### Fixed

- The network verdict clears itself when the network comes back.
- Every device row can be renamed, including the one you are sitting at.
- No on-screen keyboard key on a terminal that already has a hardware keyboard.

## [0.6.5] - 2026-08-19

### New

- Close a session straight from the sidebar.
- Harness settings sheets corrected, with compaction on a slider rather than a
  number field.

### Fixed

- OpenCode: read the version 2 schema, and count a migrated message once rather
  than twice.
- iPad: the native intro, and no split view nested inside a split view.
- The global tasks screen is gone from iOS, where it duplicated the per-folder
  boards.

## [0.6.4] - 2026-08-19

### New

- Name any device on the account, from any surface.
- Every workspace gets its own Notes section.
- iOS: a colour-highlighted file editor, and drawn empty states instead of a
  sentence explaining the emptiness.

### Fixed

- The kitty keyboard announcement no longer leaks into the terminal emulator.
- The Sessions wireframe ends when the answer lands, rather than pulsing on.

## [0.6.3] - 2026-08-19

### New

- Hermes Agent and Kilo Code in the launcher, with their official marks. Hermes
  installs without its interactive setup wizard.
- Notes get their own screen, kept per folder or unfiled.
- Harness settings open from the launch tile badge, as a form rather than a
  popover.

### Fixed

- Terminal clicks are sent as SGR mouse events, so mouse-aware programs see them.
- Recovered Claude Code rows fold into Claude Code instead of appearing as a
  separate tool.
- A session meter with nothing in it reads `0% ctx · $0.00 · 0k` rather than a
  blank.

## [0.6.2] - 2026-08-19

### New

- Add, archive, and capture tasks from the phone.
- Session metering for Codex, OpenCode, and Antigravity.
- iPad gets the phone's tab bar, and the terminal keyboard gains shift and
  back-tab.

### Changed

- A session row leads with context used, not with money.
- A note stays on the board it was written on.

### Fixed

- The host stopped rescanning every log on every poll, and the catalog's context
  windows are indexed at load. Both were paid on every single reading.
- The sidebar's board counts are cheap and quiet.
- A context reading survives the catalog not knowing the model.

## [0.6.1] - 2026-08-18

### New

- Run workflows and automations from the phone.
- The iPad gets a workspace of its own for those jobs.

### Fixed

- iOS listens for `PurchaseIntent`, so Streamlined Purchasing can be turned off.

## [0.6.0] - 2026-08-18

### New

- Workspace navigation, rebuilt. A workspace opens to its own sections in the
  sidebar, the every-folder screens fold under one Global group, and a scoped
  board says which folder it is showing.
- Open tabs are kept across launches.
- The global task board gets a workspace selector.
- iOS opens a folder to the same seven sections the Mac lists, and can read a
  change on the phone.

### Fixed

- A session is metered from when it started, not from the folder's whole
  history.
- A new session fills the empty half of a split rather than replacing the other.
- iOS reads a folder's git state instead of the snapshot it was tapped with.

## [0.5.0] - 2026-08-17

### New

- Workflows: graphs that compose agents, automations, shell commands, and a
  person gate. A library that draws them as graphs, a rebuilt builder, condition
  and bounded loop nodes, a workspace picker at run time, and live output you
  can follow.
- Designing a workflow from a prompt defaults to a cheap fast model, and
  produces a draft rather than a run.
- Automations get a rhythm and a history.
- The Devices screen is drawn as a network.

### Fixed

- The workflow editor is usable at any window size, and the canvas stays off
  iOS, where it had nothing to draw on.

## [0.4.4] - 2026-08-17

### New

- Reorder workspaces by dragging, and close tabs from the menu.
- Launcher tiles you hid stay hidden, stored on the host, so a second machine
  agrees.
- iOS gets the desktop's harness marks.

## [0.4.3] - 2026-08-16

### New

- Hide agents you do not use, archive finished cards, and reuse the dock tile.

### Fixed

- Dock relaunch after an update is hardened, and the updater waits for the
  OpenCode TUI rather than racing it.

## [0.4.2] - 2026-08-16

### New

- Run tasks in front, pin models, and fit a tiled window.

### Fixed

- Run buttons show on completed tasks, and the move labels say what they do.
- Prompt flags reach interactive Antigravity and OpenCode sessions.

## [0.4.1] - 2026-08-16

### New

- Automations can queue jobs, cards reorder, and transcripts are parsed into
  tool rows.
- Panel marks unified across the app, with save confirmation on cards.

### Fixed

- A queued job cannot race another, and it inherits the scheduler's budget.
- Runs persist before draining, and the budget is honoured rather than reported.
- Headless runs skip permission prompts instead of hanging on them.

## [0.4.0] - 2026-08-16

### New

- Automations: recurring agent jobs owned by the daemon, with live model lists,
  streamed output, and a budget each one stops at.
- Plan limits get their own share card.
- Pin today, pin a launch tab, and keep the inspector open across destinations.
- Selected local models are passed into the launchers that support them.
- Uninstalled launcher tiles hide behind a plus.

### Fixed

- Home pins and task drafts survive switching screens.
- Streamed automation text stays joined, and list timeouts are reaped.

## [0.3.13] - 2026-08-15

### Fixed

- An install that fails now says so, and the installer's working tree is cleaned
  up rather than left behind.

## [0.3.12] - 2026-08-15

### New

- Always-on host is a switch on the Devices screen, and iOS plans load fast.
- Account pages open inside the app, and deleting an account signs you out with
  a confirmation.

### Fixed

- The scheduler respects the always-on host's power policy.

## [0.3.11] - 2026-08-15

### Changed

- The host daemon stops with the app unless you asked for always-on, so a closed
  laptop cannot start remote shells.

### Fixed

- The always-on toggle fails loudly if launchd does not follow it.

## [0.3.10] - 2026-08-14

### New

- Smoother plan switching, session handling, and tunnel recovery.

### Fixed

- Live sockets stay live, closing is honest, and a live plan is reported as one.

## [0.3.9] - 2026-08-14

### New

- Native App Store subscriptions on iOS.
- Harness marks and a heatmap freshness line.
- The free plan keeps a year-shaped heatmap rather than a stub.

### Fixed

- The Claude Code login is found across Keychain items, not just the first.
- A live web plan blocks StoreKit, so nobody is sold the same thing twice.

## [0.3.8] - 2026-08-14

### New

- The Mac stays awake only for inbound remote work, and sleeps again after.
- Rebuilt product intro on iOS.

## [0.3.7] - 2026-08-13

### Changed

- Remote reach moves to Patron.
- The Legend mark is redrawn as a crest shield.

### Fixed

- A successful sync is no longer reported as a rate limit, and a row count of
  429 is a row count.
- Host silence shows in the footer instead of raising an alert.

## [0.3.6] - 2026-08-13

### New

- LM Studio and Ollama say why they are empty instead of showing nothing.

### Fixed

- The tunnel tries every resolved address, bounds its DNS, and aborts a stalled
  handshake.
- Release downloads follow redirects. Snapshot fetches deliberately do not.
- A phone counts as a device slot.
- The price book refreshes at launch without needing the CLI installed.

## [0.3.5] - 2026-08-13

### New

- Edit a workspace file on iPhone and iPad.
- Legal pages open without leaving the client.

### Fixed

- The editor no longer rewrites text while an input method is composing.
- The account's plan limits stay current with no window open.
- One clock drives every relative time, and the terminal stops costing more the
  longer it runs.

## [0.3.4] - 2026-08-12

### Fixed

- Terminal output is lossless, with the backpressure gaps closed, and stays live
  through interruptions.
- The tunnel bounds its backpressure, holds one starter at a time, and clears
  held credentials on logout.
- Recovered days written by an older build can leave the machine again.

## [0.3.3] - 2026-08-12

### New

- The archive keeps seven daily copies of itself, logrotate style, because it
  cannot be rebuilt once the tools that wrote your transcripts delete them.
- Per-day and lifetime vendor totals of our own, kept next to the vendor rollup.
- A day that was worked but cannot be priced now looks like a worked day in
  every view.
- Terminal panes accept dropped files.

### Fixed

- Recovery restores only what is lost, and refuses a reading that cannot be true.

## [0.3.2] - 2026-08-12

### New

- A mobile workspace surface with a terminal, files, and ports.
- Plan limit sync, and phone reach to a host.
- Pull to refresh everywhere, at a rate a thumb cannot abuse.
- Devices are named properly, and a host opens from its page.

### Fixed

- Connect and disconnect report the truth.
- Terminals keep draining under a full-screen game, and stay responsive when you
  come back.

## [0.3.1] - 2026-08-11

### New

- The iOS client, with the devices and insights screens on a phone.
- The host can run as a client with no archive of its own.
- The account breaks down by model, harness, and day.

### Fixed

- An update is verified against the build it replaces.

## [0.3.0] - 2026-08-11

### New

- The workspace sidebar is rebuilt around live sessions, and a session reports
  whether it is actually working.
- A real About window, and long breakdowns are paged.

### Fixed

- Workspace terminals stay mounted across destinations, and keep their
  scrollback.

## [0.2.9] - 2026-08-10

### New

- The working tree review gets a tab of its own, showing who wrote each commit
  and opening the one you click.
- Automation schedules expand to wake-compatible frequencies.

### Changed

- Destructive actions ask first, and the accessibility pass that came with it
  covers the same screens.

### Fixed

- Secrets, login URLs, redirects, and updates hardened, socket requests capped,
  and workspace paths contained.
- Scan and sync no longer wait on the session mutex.

## [0.2.8] - 2026-08-09

### New

- Sidebar toggle marks, shortcuts, and a hover path bubble.

### Fixed

- The white flash when switching, the ghost overlay on Cmd+B, and the stock
  sidebar toggle painting before it could be neutralised.

## [0.2.7] - 2026-08-09

### New

- A logo splash, then pulsing wireframes, then content, so the first frame is
  never an empty window.
- Retry or download by hand when an update fails.

### Fixed

- Terminals start without an empty blink, warm shells are kept ready, and a
  shell spawn never blocks on the login environment.

## [0.2.6] - 2026-08-08

### New

- Pi in the launcher.
- The console shows the moment a session is requested.

### Fixed

- Unnamed machines take a name from what this Mac knows.
- The price book reloads after the daemon refreshes it.
- The launcher catalog compiles on Windows.

## [0.2.5] - 2026-08-07

### New

- Muse in the launcher.
- An open source licenses sheet in Account.
- The price book refreshes automatically from the daemon.

### Fixed

- A Disconnect stays disconnected until an explicit Connect.
- The multiplexed tunnel stops losing channels and streams.
- The dock icon refreshes after an in-place update.

## [0.2.4] - 2026-08-07

### New

- Remote machines: a persistent multiplexed tunnel, remote terminal sessions,
  directory registration, and a host-aware launcher, so a folder on another
  machine behaves like a local one.
- Open a remote machine's localhost port in a browser tab.
- A presence light before every machine name, and account device rows.

### Fixed

- Channel buffers and proxy listeners are bounded, and targets stay loopback-only.
- A dead peer's folders drop out of the sidebar.

## [0.2.3] - 2026-08-06

### New

- Responsive layout, a floating inspector, and an agent run polish pass.

### Fixed

- An audit pass over terminal colours and app-native controls.
- Shorter lock scope, cached transcript parsing, and deduped fetches.

## [0.2.2] - 2026-08-06

### New

- Workspaces onboarding, a launcher toggle, bypass permissions, and a responsive
  layout.
- A heatmap day-detail popover on hover, sized to the display.

### Fixed

- The host, the updater, the layout, and the account flows all self-heal rather
  than needing a restart.

## [0.2.1] - 2026-08-05

### Fixed

- A crash, a lag, and seven other defects reported from v0.2.0 testing.

## [0.2.0] - 2026-08-05

### New

- The macOS desktop app. Home, Insights, workspaces with a file tree and git
  history, agent sessions in a real terminal owned by a host daemon, and an
  in-app browser.
- Every screen draws as a wireframe while it loads.
- The app offers to move itself into Applications on first launch.
- An expired Claude Code login is renewed rather than reported.

### Fixed

- Bridge calls get their own threads, a timeout, and a lock.
- Folders and terminals stay off the session lock, and the PTY output buffer is
  trimmed in blocks rather than on every read.

## [0.1.3] - 2026-08-03

### New

- A model catalog: publisher, context window, capabilities, and public benchmark
  scores for the models in your archive, with faster rate lookup behind it.
- Colour and box drawing degrade on terminals that cannot do them.

### Fixed

- Every HTTP client has a connect timeout.

## [0.1.2] - 2026-08-02

### New

- List rates are fetched as a hosted snapshot rather than shipped in the binary.
- Cache write tiers are emitted, and Cursor's automatic pricing is corrected.

## [0.1.1] - 2026-07-31

### Fixed

- The installer runs under dash on Linux, on macOS's bash 3.2, and detects the
  architecture on Windows without relying on RuntimeInformation.
- Scheduled sync is hardened and repairs a previous install.

## [0.1.0] - 2026-07-30

### New

- First release. A local usage archive with parsers for every supported AI
  coding tool, one normalized schema, and reports by day, week, month, model,
  project, and session.
- A full-screen interactive client that refreshes the archive on open.
- Vendor fetches for the sources that cannot be read off disk, and opt-in
  profile sync to tokenstat.ai.
- An MCP server over the same core, so an agent can query the archive.
