# AGENTS

## Product
- 美育集: a landscape iPad app for art-exam (美术艺考) students, studio teachers and studio staff, built around the marking system (阅卷系统).
- The iPad build supports both real school accounts and eight local demo identities. The app name is 「美育集」. The logo is the ArtEd.Hub / 美育集 lockup in `assets/images/brand/meiyuji_logo.png`; the square app icon uses the 「美育集」 wordmark.
- Product plan and implementation: `docs/美育集3.1产品与交互方案.md`, `docs/美育集3.0产品方案.md`, `docs/美育集3.0实施规格.md`. Design rules and component library: `docs/设计规范.md`. Backend gaps before going live: `docs/后端缺口清单.md`. How the iPad app, the new backend `art_road_api`, the admin console, the mini program and the old marking system fit together, who owns which data and the state of each data loop: `docs/项目关系与数据闭环.md`. Run instructions and demo accounts: `README.md`. Audit findings and fix records: `docs/走查问题清单.md`, `docs/走查/`.

## Current Rules
- All feature work uses Flutter. UI and business state stay strictly separated: feature folders `data/` (repository + models) → `state/` (Riverpod StateNotifier controllers) → `ui/`.
- Read this file before every change and continue with the existing architecture.
- After every change run `dart analyze lib test` (must report no issues) and `flutter test --no-pub`. `flutter analyze` crashes on this machine.
- Dependencies resolve offline only (`flutter pub get --offline`). Do not add packages without the user's approval.
- No music wording or imagery anywhere: strings, comments, asset names and pictures. Subjects are 素描 / 色彩 / 速写 (plus 美术常识 / 文化课); use `ArtSubject` for subject labels and colors.
- A studio has one kind of lesson. Never bring back 大课 / 小课 or 大班 / 小班, lesson or class `type` fields, lesson applications, teacher or student sign-in / sign-out, lesson ratings or admin confirmation:
  - a lesson belongs to a class and is on the timetable the admin arranges in 排课与课表;
  - the teacher signs the whole class in once (签课: `courseClassSignAll`, `signStatus` 0 or 2) and adjusts single students;
  - students do not sign in; their 课堂考勤 page is read-only and shows how the teacher marked them;
  - `test/single_lesson_type_test.dart` and the word scan in `test/smart_campus_views_test.dart` guard this.
- Every API the app calls must have a demo fixture with art-themed data, and demo data must stay consistent across modules (same students, teachers, exams, timetable, counts and scores). Demo times go through `DemoClock` so they land in daytime.
- Pages fall into two groups with different visual rules. Check which group a page is in before changing how it looks:
  - Kept pages preserve the read-only music reference implementation: page-specific font sizes, weights, dimensions, assets and interactions take priority over the generic token restrictions below. Keep art branding, art content, current routes and working state contracts. Do not restyle them. They are 首页 (`/`), 小美同学 (`/personal-Ai`), 校园资料 (`/school` and its sub pages), 我的云盘 (`/courseware`), 视频中心 (`/video-tutorial`), 智慧校园 (`/smart-campus`), 校圈 (`/circle`), 个人中心 and its sub pages, 我的笔记, 我的收藏, 题库, 资讯, 操作指南, 意见反馈, the login / register / reset pages, and the shell itself (left nav, top bar, notices).
  - New art pages share one visual language of their own and are being moved to it page by page: 电子书刊 (`/ebooks`), 素材中心 (`/gallery`), 优秀课件 (`/micro-lessons`), 集市 (`/market`), 学情 (`/study`, including the principal's 全校学情), 教学报告 (`/teaching-overview`), 作品 (`/artworks`, `/artworks/excellent`, `/artworks/lead-reviews`), 画室工具箱 (`/toolbox` with its 17 tools), 招生 (`/admissions`) and 学生问题 (`/learning-issues`). The floating tool rail and 小画 keep their current look unless the user asks. 今日 (`/today`) keeps its data look (gradient hero and highlight tiles) by Gary's choice and is not moved to the new-page language.
  - UI work on a new art page follows the UI partner skill in `.cursor/skills/ui-partner/SKILL.md`: look at the rendered page first, then change it, then look again. The visual language is `docs/新页面设计语言.md`; progress per page is in `docs/走查/新页面统一进度.md`.
  - Kept pages also use `lib/core/ui`, so the default look of an existing kit component or color token must not change. Add a new component or a new variant instead.
  - Exception approved by Gary: tapping an image anywhere, kept pages included, opens the shared full-screen viewer `showImageGallery` (`lib/core/widgets/image_gallery_viewer.dart`). Only the viewer follows the new-page language on kept pages. Its art tool bar lives in `art_toolbox/ui/viewer` and is injected through `imageViewerToolkitProvider` (overridden in `main.dart` and `tool/qa/page_preview_test.dart`), so `lib/core` does not import features. Face and ID photos pass `tools: false`. The floating tool rail hides on `imageViewerRouteName`.
- UI is built from the component library `lib/core/ui` (import `ui.dart`) and follows `docs/设计规范.md`: brand #715EFE only for primary actions, selected states and key numbers; font sizes 12/13/14/16/20/24/32 only; no tap or press animations (selection switches instantly, only overlays fade, ≤200 ms); confirmations via `showAppConfirm` (`danger: true` for destructive actions); icon-only buttons need a `semanticLabel`.
- Copy must pass the banned-word list `D:\桌面\艺考网-阅卷系统\阅卷系统\yikao-marketing\brand\compliance\banned-words.json` (no absolute words, no score or admission promises, no unbacked AI claims).
- Commit locally after each verified phase. Push only when the user asks; GitHub `art_road` main feeds the Codemagic iOS build. The iOS bundle id is `com.uniapp.meiyuji` (App Store Connect app 「美育集」, Apple ID 6841427172, team 7FH67H68U4); `com.uniapp.music` belongs to 音乐之路 and must not be reused.

## Layout Notes
- Landscape dashboard shell (`ShellScaffold`: left nav + top bar) on a 1180×820 design base. `DashboardScaleScope.ui()` is identity now; kit components use fixed tokens. Kit overlays (`showAppDialog` / `showAppConfirm` / `showAppDrawer`) work inside and outside the shell; the legacy `showScaledDialog` / `showConfirmDialog` also inherit the shell scale when present and fall back to identity outside it.
- Content is split three ways; keep it that way when adding features:
  - 首页 (`/`) is the same portal for every role, laid out like the music reference: banner, nine quick actions, three subject cards, the timetable column and 最新. No role cards here.
    - `buildQuickActions(role)` returns the same nine entries in the same order (学情、工具、作业、题库、作品墙、集市、群聊、资讯、校圈). Only dorm managers swap 学情 / 作业 for 校长信箱 / 查寝.
    - The right column shows the personal timetable for students and teaching staff, the school-wide timetable for admins and principals (`homeRoleSeesSchoolTimetable`), and the duty times for dorm managers.
  - 今日 (`/today`) is the guided daily board: what to do today, what is next and what is left. Every role shares one layout and only the content changes:
    - a brand-gradient hero with the greeting, a progress ring and one 「下一步」 card (Gary chose to keep this data look over the plain new-page header, 2026-12-02);
    - four highlight tiles;
    - a morning-to-night timeline checklist (优先处理 / 上午 / 下午 / 晚上 / 今天内完成) with a 「现在」 marker, tick, snooze, skip and personal steps, and a how-to drawer per step;
    - chart cards on the right, people to follow up and shortcut tiles.
  - Analytics and reports stay in 学情. The principal's 全校学情 opens `PrincipalOverview`, laid out like 今日 by Gary's choice (2026-12-02): a gradient hero with the campus picker, the attendance ring and one 「先处理」 card, four tiles (今日新交作品、点评及时率、模考均分、点评超时), then the seven-day trend and recent works on the left and the 教学报表 list with today's attendance and 常用管理 on the right. It paints `AppColors.page` itself so it sits on the shell background like 今日.
- Shared shell areas such as the left navigation and top bar stay reusable and stable.
- Left nav keeps 首页、今日、小美同学、学情（教职）、电子书刊、校园资料（学校开启时）、优秀课件、素材中心、我的云盘、视频中心、智慧校园、个人中心, plus a fixed footer 「意见反馈」.
  - 今日 sits right below 首页: students see 「今日学习」, staff see 「今日工作」 (`todayNavLabel`). Its badge is the number of pending items (`todayPendingCountProvider`, applied in `ShellScaffold`).
  - 电子书刊 sits above 校园资料 and opens `/ebooks` (书库 / 我的书架). 优秀课件 sits below 校园资料 and opens `/micro-lessons`. 素材中心 sits below 优秀课件 and opens `/gallery`.
  - Staff see 班级学情 and the principal sees 全校学情; students open 学情 from the home quick actions; dorm managers and admissions teachers do not see 学情.
  - Admissions teachers get 「招生工作台」 (`/admissions`) right below 今日 instead, so they also have twelve items. The principal opens the read-only 招生数据 from the 教学报表 list in 全校学情.
  - 我的笔记 and 我的收藏 open from 个人中心 and highlight it. Staff have twelve items, which fit 1180×820 and 1024×768 without scrolling; move an entry elsewhere before adding a thirteenth.

## Architecture
- Routing: Navigator 1.0 `onGenerateRoute` with `RoutePaths`. Art routes and their arguments:
  - `/today` → `TodayPage` (no arguments; the role comes from the session)
  - `/study` → `StudyCenterPage` (`examId`, `view`, `subjectId`); `view: 'critique'` opens the paper viewer in 讲评 mode
  - `/artworks` → `ArtworksPage` (`artworkId`)
  - `/gallery` → `GalleryPage` (`subject`, `keyword`, `category`, `workId`)
  - `/toolbox` → `ArtToolboxPage` (`tool`, `imageUrl`, `title`); `tool` is an `ArtTool.key` from `art_toolbox/data/toolbox_catalog.dart` (17 tools in three groups). Other modules deep-link by key, so never rename an existing key.
  - `/ebooks` → `EbooksPage` (`bookId`)
  - `/micro-lessons` → `LearningTopicsPage`; `/market` → `MarketplacePage` (creative_hub data/state/ui).
  - `/admissions` → `AdmissionsPage` (`leadId`, `stage`, `create: true`); `stage: 'due'` filters to overdue and today's follow-ups.
  - `/learning-issues` → `LearningIssuesPage` (no arguments; it highlights 今日, where its shortcut lives).
 - `/teaching-overview` → `TeachingReportPage` (a `TeachingRequest`: `report`, `campus`, `parameter`; open it with `openTeachingReport`). It highlights 学情 in the left nav. Every report shares the data-page look: a gradient `ReportHero` (title, back / school · campus / refresh on glass, the scope line), a ring and focus card plus `AppDataTiles` from `report_headline.dart`, then white cards. Filtering, sorting and per-report numbers live in `teaching_overview/state` (`teaching_student_query.dart`, `teaching_report_stats.dart`, `teaching_report_summary.dart`); long lists are slivers built on demand inside `ReportSliverCard`.
- 招生 (`admissions`): leads go from 采单 to 成交 with at most three free-form communications per owner (not a fixed 了解/试课/成交 script). A fourth under the same owner is rejected; three without a deal move the lead to the public pool (`stage: pool`, empty `owner`) where another admissions teacher can `POST /leads/{id}/claim` and start a new three-communication cycle (`roundBase`). `GET /app/admissions/overview` returns the leads with a server-computed `followUpState`, funnel (采单 → 已沟通 → 成交), `poolCount`, sources, per-owner stats, the last-seven-day numbers and `canEdit` (admissions teacher only; admins and the principal read). Writes (`POST /leads`, `/leads/{id}/communications`, `/leads/{id}/claim`, `/leads/{id}/update`) return the whole overview. The admissions teacher's 今日工作 (`today_admissions.dart`) turns each overdue or due-today lead into an automatic step that is done once a round is recorded that day.
- 学生问题 (`learning_issues`): teachers raise an issue from the artwork review workspace or the critique workspace (`showLearningIssueCreateDrawer`), students see theirs, teachers see the ones they raised, admins and the principal see all. Each row carries `reviewState` (`open` / `due` / `resolved`) and `canResolve` from the API; only the raising teacher or the principal can resolve. Students get a Today step 「按老师的建议练习」 (kind `issue`); teachers get a count step 「复查学生问题」 for issues past their review date.
- Creative Hub fixtures use DemoStore for topics, resources, listings, per-user favorites and immutable order snapshots. Purchases are explicitly demo transactions.
- On iOS there is no in-app commerce until Apple in-app purchase is wired (App Store guideline 3.1.1): `inAppCommerceEnabledProvider` is false there, which hides the top-bar 算力 pill and every price, purchase, order, publish and trade-type label in 集市 (only 发现作品 and, for managers, 集市审核 remain). New commerce UI must check it; preview the iOS build with `--dart-define=COMMERCE=off`.
- Artwork teacher reviews are independent per assigned teacher; `teacherStageComplete` gates leader review. Principal scores remain separate from the teaching reference score.
- Artwork list pages (the student 作品档案, the staff queue 作品点评 / the principal's 全部作品, 优秀作品墙 and 复核池) use the data-page look of 今日 / 全校学情: a gradient hero with a ring and an `AppDataFocusCard`, up to four `AppDataTiles`, then white `AppCard`s (`artworks/ui/widgets/artwork_data_hero.dart`). The student detail and the review workspace are `AppCanvasLayout` with the save buttons in the title bar; their routes paint their own surface, so they wrap themselves in `ShellPageSurface`. `showArtworkUploadDialog` opens a right-side drawer (`AppDrawer`, 560 wide); 智慧校园「我的作品」 and Today open the same drawer.
- A pin is added by tapping the painting (then typing) or by long-pressing it and speaking. Holding shows the full-screen `VoiceRecordOverlay` driven by one `VoiceRecordSession` per page (`artworks/ui/widgets/voice_record_*.dart`; release to upload, slide up to cancel, under one second is discarded); the mic button in the panel uses the same session. Pins with a voice note show `ArtworkMarkVoiceTag` (length, countdown while playing) through `ArtworkMarkPin.hasVoice` / `voiceSeconds`. The critique workspace reuses all of it. Tests and the page preview replace the microphone with `VoiceRecordSession.debugCreateCapture`.
- Pins (定点点评) carry a student `response` (`FIXED` / `UNCLEAR`) set through `POST /app/artworks/{id}/marks/respond`; only a change to `UNCLEAR` notifies the teacher. A resubmitted version shows the previous version's pins read-only with a focused before/after compare.
- 班级学情 (`StaffStudyView`) reads the class statistics (distribution, campus comparison, per-subject rows) from `staffStudyStatsProvider` and the ranking from `staffRankedRowsProvider` in `study_center/state/staff_study_stats.dart`; they recompute only when the rows, subject, grade rules or search change, so do not compute them in `build`. A student's report and score curve opened from there reuse `StudentReportView` / `StudentGrowthView` with `archiveId`.
- 月考讲评 is one critique per exam + subject, stored in `DemoExamCritiqueStore` (`exam_critiques:v1`) and served by `marking_critique_fixtures.dart`:
 - representative papers (`shared`) are visible to every student in that exam; a personal critique only to its owner; drafts stay hidden until published;
 - whether someone may edit comes from the API's `access.canEdit` (subject teachers from the artwork teacher roster plus group leaders of that subject); the client never decides by role;
 - paper pins reuse the artwork pin widgets and limits;
 - the study payload's per-subject `critiqueAvailable` / `critiqueUnread` drive the 「讲评 · 新」 tag and the Today step 「听讲评」.
- Photo straightening is pure maths in `lib/core/art/photo_rectify.dart` (homography, quad checks, `rectifyPhoto` for `compute`); the page is `artworks/ui/artwork_photo_straighten_page.dart`. Gouache mixing recipes live in `art_toolbox/data/gouache_pigments.dart` + `art_toolbox/logic/pigment_mix.dart` (CIEDE2000) and are labelled as estimates.
- Full-screen compare pages push with `imageCompareRouteName` (from `app_compare_view.dart`); the floating tool rail hides there, as it does on `imageViewerRouteName`.
- FL Chart 1.3.1 is cached with the user's one-time download approval; keep future dependency resolution offline.
- Notifications carry `targetType` + `targetId`; the mapping to routes lives in `lib/features/shell/navigation/shell_notice_routes.dart`.
- First-login guide per role: content in `lib/features/help_guide/data/role_guides.dart`, seen flags `role_guide_seen_v1:<role>` in SharedPreferences.
- Two API clients in `lib/core/providers/app_providers.dart`:
  - `apiClientProvider`: platform API (api-v2), paths `/app/user|common|msg|courseware/*` and `/app/school/v2/*`.
  - `markingApiClientProvider`: marking API (exam-api), students send `app-token`, teachers `school-token`.
 - Both fall back to the old marking system (`AppConstants.legacyApiBaseUrl`) when the new backend answers `404 接口不存在` on a path in `ApiClient.legacyBasePaths` (mirrors the backend's `PROXY_BASE_PATHS`, used while its `LEGACY_PROXY_ENABLED` is off). The retry sends only the matching token header; a legacy 401 becomes 403 so the session stays.
- Art kit: `lib/core/art/` (`ArtSubject`, `ArtColors`, `ArtText`, `formatScore`), `lib/core/widgets/art_widgets.dart`, `art_subject_card.dart`.
- Art modules: `study_center`, `artworks`, `gallery`, `ebooks`, `art_toolbox`, `today`. Toolbox tools work fully offline and run image processing through `compute`.
- Today (`lib/features/today`):
  - The page renders one payload, `POST /app/today/board`, and does not assemble data itself. Every write (`/app/today/step/complete|reopen|skip|restore|snooze|save|delete`, `/practice/log`, `/people/follow`, `/tip/dismiss`) returns the updated board, which `TodayController` swaps in. The contract for the backend is in `docs/后端缺口清单.md`.
  - The demo board lives in `lib/core/demo/fixtures/today/` with one builder per role. Add a step or chart there, not in the client.
    - Live numbers come from other modules' demo routes through `TodayContext.platform()` / `.marking()`, so they match those pages (timetable, artwork tasks and reviews, approvals, dorm checks, principal overview). Do not hard-code a number another module already serves.
    - History series (last seven days) are seeded per account and day with `TodayContext.seeded`, so they stay the same within a day.
    - Writable state (ticks, skips, snoozes, personal steps, practice minutes, follow-ups, the tip flag) sits in `DemoStore` under `today_board`, one entry per account, and resets when the date changes.
    - Count steps use `todayCountStep`: the first count seen that day is the total, what has been cleared since is the progress, and a cleared step stays as done.
  - A step is `manual` (the person ticks it) or automatic (its status follows module data). Only manual steps can be ticked; only optional steps can be skipped or snoozed; lessons and dorm checks keep their time.
  - Actions are typed strings (`route`, `campus`, `report`, `upload`, `schedule`, `tool`, `gallery`, `practiceLog`) resolved in `ui/today_actions.dart`; `campus` and `report` carry `CampusEntry` / `TeachingReport` names. An unknown type does nothing, so the API can add one before the client knows it.
  - Charts: forms and colors follow `ui/today_style.dart` (`TodayPalette`). One brand hue per series, green / amber / red only for status with a label beside it, no pie or donut, no second axis, and the three subject colors are not used to tell series apart. Columns and lines offer a data-table view; every chart exposes `table` text for screen readers. FL Chart runs with `duration: Duration.zero`.
- Generic modules kept from the original platform and art-ified: `ai_chat`, `courseware` (incl. cloud drive), `video_tutorial`, `my_notes`, `my_collection`, `quiz_practice`, `circle`, `school`, `smart_campus`, `personal_center`, `help_guide`, `feedback`, `consultation`.

## Demo Mode
- Select the data source per account. Login, SMS and password recovery recognize the eight exact demo mobiles. Authenticated feature requests and socket connections use the current session. Keep real accounts on the configured backend even when the server is unavailable. `main.dart` initializes the demo fixtures before `runApp`.
- Each `ApiClient` gets a `DemoApiInterceptor` that answers through a `DemoRouter` (`DemoBackend.platform` / `DemoBackend.marking`):
  - handlers return the `data` payload; the interceptor wraps `{code: 0, msg: 'ok', data}`;
  - throw `DemoApiException` for business errors;
  - literal routes win over `{param}` routes;
  - unmatched routes return null data and are logged, so add a fixture instead of relying on that.
- Fixtures live in `lib/core/demo/fixtures/` (`platform_core_*`, `content_*`, `interaction_*`, `campus/campus_a_*`, `campus/campus_b_*`, `marking_*`). Register new groups in `demo_fixtures.dart`.
- `DemoStore` (memory + SharedPreferences, key prefix `demo_store:`) holds all writable demo state. `DemoStore.reset()` restores the seeds and is wired to 「重置演示数据」 on the login page, so never keep mutable demo state in static fields.
- `DemoMedia`: on io a loopback HTTP server serves bundled assets (`/a/<asset>`) and uploads (`/f/<id>`, with Range support); on web it uses asset URLs and blob URLs (blob uploads don't survive a reload). Reference assets as `asset:assets/demo/...` and resolve them with `DemoMedia.url`.
- `DemoSocketBridge` injects frames into `ChatSocketService`: AI streaming (type 10004 deltas + 10005 final) and chat pushes (type 2001).
- Identity: `DemoAccounts` (student / teacher / head teacher / dorm manager / admin / principal / admissions teacher, mobiles 13809310001–07, plus the group leader 张明远 on 13809310012). Tokens look like `demo.<role>.<mobile>`; resolve them with `DemoAccounts.fromToken`.
  - A group leader (教学组长) is a teacher with leader rights, not a backend role: `myInfo.user.role` stays `teacher` and `myInfo.user.groupLeader.subjects` lists the subjects they lead (`ShellUser.groupLeaderSubjects`). Branch on `DemoRole.teaches` / `DemoRole.managesSchool` in fixtures instead of comparing single roles.
  - The principal (`principal`) sees all three campuses, shares the admin console in 智慧校园 and owns the 校长信箱 inbox.
- Data:
  - `DemoMarkingData` is a deterministic port of the uni-app mock data (mulberry32 RNG): 示范画室, three campuses, exams 21–27, 40 students, judges / trimmed mean / arbitration, A–E bands.
  - `DemoCampusData` covers classes, staff, timetable and dorm beds; `DemoArtworkData` and `DemoFavorites` cover artworks and favorites.
  - `DemoArtworkStore` owns artwork versions and tasks. Campus homework adapters project their existing response shapes from this store. Teaching reports combine the same works and tasks with the campus sign records and marking results.
  - Smart campus part A and part B keep separate stores; only leave records are bridged between them.

## Platform Notes
- The `windows/` and `linux/` folders were removed (plugin symlinks require Developer Mode on this machine).
- iOS: `AppAudioSessionCoordinator` (channel `com.yyzl.art/audio_session`) is the only `AVAudioSession` owner, used by voice messages and recording; `NoteCanvasZoomCoordinator` uses channel `the_road_of_art_flutter/note_canvas_zoom`.
- Android `MainActivity` sets `FLAG_SECURE`. All platforms are landscape only.
- Native changes can't be compiled on this machine (no Xcode / Android SDK); verify them on a Mac.
- Web QA:
  - build with `tool/build_web.ps1` and serve `build/web`;
  - screenshot every role at 1180×820 with `node tool/qa/screens.mjs --out=build/qa/after` (steps in `tool/qa/pages.mjs`; Playwright is loaded from `D:\桌面\examAdmin`, no new dependency; set `PLAYWRIGHT_FROM` to another `package.json` that has `@playwright/test` to override); add a step when you add a page or entry;
  - in automated browsers, enable Flutter semantics (click `flt-semantics-placeholder`) before clicking;
  - Web QA enters Chinese text with Playwright `keyboard.insertText`. Use widget tests for field geometry and validation states.
  - render a single page without a web build with `flutter test --no-pub tool/qa/page_preview_test.dart` (shots, roles and sizes are listed at the top of that file; images land in `build/qa/preview/`);
  - for UI changes to a kept page, use `D:\桌面\music\musicDemo` at `80e9dd3c` as the read-only reference (new art pages follow `docs/新页面设计语言.md` instead). Compare the affected entry, subviews and interaction states at 1180×820 and 1024×768 (`screens.mjs --width=1024 --height=768`), record any deliberate differences for art-specific content in `docs/走查/音乐之路界面对照.md`, and repeat affected checks after fixes. Add an expected visible control or result to new QA interaction steps so a fallback page cannot pass on screenshots alone.
