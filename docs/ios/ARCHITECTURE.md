# How the iPhone app is put together

Read with `PORTING.md` (naming rules) and `DECISIONS-IOS.md` (why things differ from the plan).

## Packages (`ios/Packages`)

| Package | Depends on | What it holds |
|---|---|---|
| `KeptCore` | nothing | The rules, layouts and copy from Android's `core/domain`, ported 1:1 and tested. `Dates.swift` (java.time stand-ins), `RequiredPermissions.swift` and `IPhoneCopy.swift` (iPhone-only rules and wording). |
| `KeptData` | KeptCore, GRDB | One SQLite store in the App Group container: the Room tables and what Android keeps in DataStore. Repositories, `HabitActions`, `RolloverRunner`, `TimeSource`, `KeptGraph` (builds everything), and the seam protocols (`Ports.swift`, `DayCompletion.swift`, `DataAnalytics.swift`). |
| `KeptUI` | KeptCore | Tokens, `KeptText` and the type scale, sky and hill, components, icons, Sprig, petals, moments, share card. |
| `KeptAnalytics` | nothing | `Analytics` protocol, the opt-out gate, event and screen names; `KeptAnalyticsPostHog` is the SDK-backed client (app only). |
| `KeptAccount` | KeptCore | `AccountRepository` protocol, states, `NoAccount`; `KeptAccountSupabase` is the real one (app only). |
| `KeptFeatures` | KeptCore, KeptData, KeptUI, KeptAnalytics, KeptAccount | Every screen and view model, and the navigation shell. |
| `KeptLock` | KeptCore, KeptData | Screen Time, in three products: `KeptLockCore` (the decision, schedules, the enforcer, the App Group files the shield reads; builds and tests on a Mac; app and all extensions), `KeptLock` (Apple's frameworks: authorization, the settings store, the exceptions blob; app and monitor), `KeptLockUI` (the exceptions picker and rows, the shield icon writer; app only). |
| `KeptNotify` | KeptCore, KeptData, KeptAnalytics | Local notifications: reminders, recap, must-do, day complete, routes. |

The app target (`ios/App`) is the composition root: it builds the real services, adapts them to
the seams, and shows `KeptFeatures`' root view. The three extensions (`ios/Monitor`,
`ios/ShieldConfig`, `ios/ShieldAction`) use KeptCore, KeptData, KeptLock and KeptNotify only.

## The data layer in one page

Read the source for signatures; these are the things that are easy to get wrong.

- **Build the graph once per process:** `KeptGraph(database: try .openShared(role: .app), …)` in the
  app, `role: .appExtension` in an extension, `try .inMemory()` with a `TestClock` in tests.
  `graph.habits`, `.days`, `.weeklyGoals`, `.sprig`, `.lock`, `.promises`, `.prefs`, `.actions`,
  `.rollover`, `.seeder`, `.time`.
- **Every Kotlin `Flow` is a function returning a fresh `AsyncStream`**, with the Kotlin name
  (`habits.observeToday()`, `sprig.state()`, `prefs.settings()`, `lock.observeState()`). It yields
  the current value first, then changes, never the same value twice. One consumer per call.
- **Every `suspend fun` is `async throws`.** Ids, counts and epoch milliseconds are `Int`.
- **Settings updates:** `try await prefs.updateSettings { var s = $0; s.dueMinute = 1200; return s }`.
  The closure is `@Sendable`: compute what you need before it.
- **`HabitEvent`** is `.completed(HabitEvent.Completed)` / `.undone(HabitEvent.Undone)`.
- **`HabitActions` is an actor**; its calls run to the end even if the caller's task is cancelled
  (Android's application scope). `complete` can throw after the tick is committed: a throw does not
  mean "not ticked".
- **A proof photo is stored as a file name** inside `ProofFiles.directory()`, not a path.
- **Exceptions are one opaque blob**: `Settings.exceptionsSelection` / `.exceptionsCount`, written
  with `lock.setExceptions(selection:count:)`. There is no list of apps.
- **After changing the set of habits or goals** (add, remove, switch daily ⇄ weekly), call
  `try await habits.syncCounts(date: time.todayKey())`. Android's 15-minute watchdog does this as a
  side effect; the iPhone has no watchdog.
- **Analytics from the data layer** go through `DataAnalytics`; the app adapts it to `Analytics`.

## Seams (who implements what)

| Protocol | Declared in | Implemented by | Called by |
|---|---|---|---|
| `LockEnforcing.refresh()` | KeptData `Ports.swift` | KeptLock | the app shell on every lock-state change and foreground; the notification action handler; the monitor extension |
| `ReminderScheduling.rescheduleAll()` / `.clear()` | KeptData `Ports.swift` | KeptNotify | the same places; Settings when the Reminders switch changes |
| `PermissionsSource.granted(_:)` / `.request(_:)` | KeptData `Ports.swift` | the app target (Screen Time from KeptLock, notifications, camera) | Home, onboarding, the permissions page |
| `RecapNotifier`, `DayCompletionReactor` | KeptData | KeptNotify | `RolloverRunner`, `HabitActions` |
| `Analytics` | KeptAnalytics | KeptAnalyticsPostHog | view models, the shell |
| `AccountRepository` | KeptAccount | KeptAccountSupabase | onboarding, Settings |
| `ExceptionsUI` (picker and rows as views) | KeptFeatures `Shared/Dependencies.swift` | the app target, with KeptLock's views | the exceptions page |
| `ReviewRequesting.requestReview()` | KeptData `Ports.swift` | the app target, with StoreKit's review sheet | `ReviewPrompter`, from the shell after the two moments |

On Android a service polls every second, so nothing has to tell the lock that state changed. On
iPhone the app shell watches `lock.observeState()` while the app is in front and calls
`Dependencies.stateChanged()` (lock refresh, then reminders) on every change. A view model does not
need to call it after a tick. Where the Android code explicitly starts the service or schedules
workers (`ForegroundWatcherService.start`, `WorkScheduler.scheduleAll`, `scheduleReminders`), port
that line as `await deps.stateChanged()`.

## A feature in `KeptFeatures`

One folder per Android feature folder under `Sources/KeptFeatures/` (`Home/`, `Settings/`,
`Onboarding/`, `Recap/`, `Gallery/`, `Celebration/`, `Lock/`, `Restore/`), one Swift file per
Kotlin file, and the matching folder under `Tests/KeptFeaturesTests/`. `Shared/` holds
`Dependencies`, `combineLatest` and anything two features need.

**View model.** A Kotlin `@HiltViewModel class FooViewModel(...)` becomes

```swift
@MainActor @Observable
public final class FooViewModel {
    public private(set) var state = FooUiState()
    public init(deps: Dependencies /*, plus the Kotlin's own arguments such as an id */)
    public func run() async          // collects the streams until cancelled; the screen calls it from .task
    public func complete(_ habitId: Int) { Task { try? await deps.actions.complete(habitId: habitId) } }
}
```

- The Kotlin `combine(...)` of flows becomes `for await (a, b, c) in combineLatest(x, y, z)` inside
  `run()`, setting `state`. `stateIn(..., initial)` is the property's initial value.
- A Kotlin `fun foo() = viewModelScope.launch { … }` becomes a plain method that starts a `Task`;
  keep the Kotlin name and parameters. Work that must outlive the screen already does, because the
  `HabitActions` and rollover calls are shielded; for other writes that Android sends through the
  application scope, use an unstructured `Task { }` that is not tied to the view.
- Dependencies come from `deps` only (`deps.habits`, `deps.actions`, `deps.analytics`,
  `deps.accounts`, `deps.permissions`, `deps.time`, …). Android's `Context`, `SavedStateHandle` and
  intents have no counterpart: drop them and say what replaced them.
- UI state types (`FooUiState`, `FooActions`) keep their Kotlin names, fields and defaults.

**Screen.** `@Composable fun FooScreen(vm: FooViewModel = hiltViewModel(), onBack: () -> Unit)` becomes
`public struct FooScreen: View` with `public init(deps: Dependencies, onBack: @escaping () -> Unit)`
that owns its view model (`@State private var vm`), calls `.task { await vm.run() }`, and renders
the stateless content view. The stateless composable (`FooContent(s: FooUiState, actions: FooActions)`)
keeps its name and parameters and is what the render tests draw. Navigation callbacks keep their
Kotlin names; the shell wires them.

**Checking a screen.** For each state the Android screenshot tests draw (see the feature's
`*ScreenshotTest.kt` / `*Shots.kt` under `app/src/test/java/com/example/kept/feature/`), write a
render test that draws the same state with `Shot.page("name") { FooContent(...) }` and compare it
with the golden of that name in `app/src/test/screenshots/` using the Read tool and
`GoldenPixels.difference(from:)`. Fix what differs. The phone captures in `docs/ios/phase0/shots/`
show the real thing in context.

**iPhone differences.** Only those in `IOS-PLAN.md` ("Lock on iPhone") and the wording in
`IPhoneCopy.swift` / `RequiredPermissions.swift`. Anything else that cannot be done the Android way:
do the closest thing, and list it in your report so the owner can be asked.

## Debugging aids to keep

Launch arguments `-seed` (run `DebugSeeder`), `-lockFrom N`, `-due N` (minutes of day), read by the
app target in debug builds, as Android reads its `seed`, `lock_from` and `due` intent extras.
