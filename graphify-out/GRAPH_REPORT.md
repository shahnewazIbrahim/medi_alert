# Graph Report - medi_alert  (2026-12-14)

## Corpus Check
- 65 files · ~71,446 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 669 nodes · 868 edges · 43 communities (34 shown, 9 thin omitted)
- Extraction: 98% EXTRACTED · 2% INFERRED · 0% AMBIGUOUS · INFERRED: 18 edges (avg confidence: 0.8)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `74eb5753`
- Run `git rev-parse HEAD` and compare to check if the graph is stale.
- Run `graphify update .` after code changes (no API cost).

## Community Hubs (Navigation)
- [[_COMMUNITY_Community 0|Community 0]]
- [[_COMMUNITY_Community 1|Community 1]]
- [[_COMMUNITY_Community 2|Community 2]]
- [[_COMMUNITY_Community 3|Community 3]]
- [[_COMMUNITY_Community 4|Community 4]]
- [[_COMMUNITY_Community 5|Community 5]]
- [[_COMMUNITY_Community 6|Community 6]]
- [[_COMMUNITY_Community 7|Community 7]]
- [[_COMMUNITY_Community 8|Community 8]]
- [[_COMMUNITY_Community 9|Community 9]]
- [[_COMMUNITY_Community 10|Community 10]]
- [[_COMMUNITY_Community 11|Community 11]]
- [[_COMMUNITY_Community 12|Community 12]]
- [[_COMMUNITY_Community 13|Community 13]]
- [[_COMMUNITY_Community 14|Community 14]]
- [[_COMMUNITY_Community 15|Community 15]]
- [[_COMMUNITY_Community 16|Community 16]]
- [[_COMMUNITY_Community 17|Community 17]]
- [[_COMMUNITY_Community 18|Community 18]]
- [[_COMMUNITY_Community 19|Community 19]]
- [[_COMMUNITY_Community 20|Community 20]]
- [[_COMMUNITY_Community 21|Community 21]]
- [[_COMMUNITY_Community 22|Community 22]]
- [[_COMMUNITY_Community 23|Community 23]]
- [[_COMMUNITY_Community 24|Community 24]]
- [[_COMMUNITY_Community 25|Community 25]]
- [[_COMMUNITY_Community 26|Community 26]]
- [[_COMMUNITY_Community 27|Community 27]]
- [[_COMMUNITY_Community 28|Community 28]]
- [[_COMMUNITY_Community 32|Community 32]]
- [[_COMMUNITY_Community 33|Community 33]]
- [[_COMMUNITY_Community 34|Community 34]]
- [[_COMMUNITY_Community 35|Community 35]]
- [[_COMMUNITY_Community 36|Community 36]]
- [[_COMMUNITY_Community 37|Community 37]]
- [[_COMMUNITY_Community 38|Community 38]]
- [[_COMMUNITY_Community 39|Community 39]]
- [[_COMMUNITY_Community 40|Community 40]]
- [[_COMMUNITY_Community 41|Community 41]]
- [[_COMMUNITY_Community 42|Community 42]]

## God Nodes (most connected - your core abstractions)
1. `Win32Window` - 22 edges
2. `AuthService` - 17 edges
3. `MessageHandler` - 12 edges
4. `MainActivity` - 10 edges
5. `FlutterWindow` - 10 edges
6. `Create` - 10 edges
7. `WndProc` - 10 edges
8. `MessageHandler` - 9 edges
9. `OnCreate` - 7 edges
10. `WindowClassRegistrar` - 7 edges

## Surprising Connections (you probably didn't know these)
- `wWinMain()` --calls--> `CreateAndAttachConsole()`  [INFERRED]
  windows/runner/main.cpp → windows/runner/utils.cpp
- `Win32Window::Win32Window()` --calls--> `Destroy`  [INFERRED]
  windows/runner/win32_window.cpp → windows/runner/win32_window.h
- `_HistoryScreenState` --references--> `AuthService`  [EXTRACTED]
  lib/screens/history_screen.dart → lib/services/auth_service.dart
- `initState` --references--> `AuthService`  [EXTRACTED]
  lib/screens/history_screen.dart → lib/services/auth_service.dart
- `_HomeScreenState` --references--> `AuthService`  [EXTRACTED]
  lib/screens/home_screen.dart → lib/services/auth_service.dart

## Import Cycles
- None detected.

## Communities (43 total, 9 thin omitted)

### Community 0 - "Community 0"
Cohesion: 0.06
Nodes (53): PluginRegistry, Point, RECT, Size, unique_ptr, RegisterPlugins(), DartProject, HWND (+45 more)

### Community 1 - "Community 1"
Cohesion: 0.08
Nodes (21): Cocoa, Flutter, FlutterAppDelegate, FlutterMacOS, FlutterPluginRegistry, FlutterViewController, AppDelegate, Any (+13 more)

### Community 2 - "Community 2"
Cohesion: 0.10
Nodes (20): FlPluginRegistry, GApplication, gboolean, gchar, GObject, GtkApplication, fl_register_plugins(), main() (+12 more)

### Community 3 - "Community 3"
Cohesion: 0.05
Nodes (43): add_medicine_screen.dart, history_screen.dart, bold, _buildBody, _buildItem, _clock, color, _confirmDelete (+35 more)

### Community 4 - "Community 4"
Cohesion: 0.08
Nodes (23): cloud_firestore, dart:async, firebase_auth, firebase_core, flutter_local_notifications, Foundation, GeneratedPluginRegistrant, +registerWithRegistry (+15 more)

### Community 5 - "Community 5"
Cohesion: 0.03
Nodes (77): Animation, AnimationController, bool get, _acc, addAllowedPointer, _armed, _atTop, axisLockRatio (+69 more)

### Community 6 - "Community 6"
Cohesion: 0.21
Nodes (13): AddMedicineScreen, _AddMedicineScreenState, HistoryScreen, _HistoryScreenState, HomeScreen, _HomeScreenState, AdherenceCard, _AdherenceCardState (+5 more)

### Community 7 - "Community 7"
Cohesion: 0.05
Nodes (43): @pragma, dart:convert, dart:typed_data, dart:ui, _actionSnooze, _actionTaken, _buildPayload, cancel (+35 more)

### Community 8 - "Community 8"
Cohesion: 0.24
Nodes (9): _In_, _In_opt_, vector, wWinMain(), string, wchar_t, CreateAndAttachConsole(), GetCommandLineArguments() (+1 more)

### Community 9 - "Community 9"
Cohesion: 0.15
Nodes (12): build, init, initializeApp, main, MediAlertApp, _requestNotificationPermission, package:firebase_core/firebase_core.dart, package:permission_handler/permission_handler.dart (+4 more)

### Community 10 - "Community 10"
Cohesion: 0.18
Nodes (10): background_color, description, display, icons, name, orientation, prefer_related_applications, short_name (+2 more)

### Community 11 - "Community 11"
Cohesion: 0.07
Nodes (25): ChangeNotifier, FirebaseFirestore, int get, AdherenceStats, compute, days, DayStat, expected (+17 more)

### Community 12 - "Community 12"
Cohesion: 0.07
Nodes (27): Color?, build, canGoBack, canGoForward, _cell, _changeMonth, color, createState (+19 more)

### Community 13 - "Community 13"
Cohesion: 0.14
Nodes (14): FormState, createState, dispose, _emailController, _error, _formKey, _hidePassword, _loading (+6 more)

### Community 14 - "Community 14"
Cohesion: 0.47
Nodes (4): GeneratedPluginRegistrant, FlutterEngine, String, Keep

### Community 15 - "Community 15"
Cohesion: 0.33
Nodes (5): Key Tools, MCP Tools: code-review-graph, Verify in the source, When to use graph tools FIRST, Workflow

### Community 16 - "Community 16"
Cohesion: 0.33
Nodes (5): handle_new_rx_page(), __lldb_init_module(), Intercept NOTIFY_DEBUGGER_ABOUT_RX_PAGES and touch the pages., SBDebugger, SBFrame

### Community 17 - "Community 17"
Cohesion: 0.40
Nodes (4): Output Format, Review Changes, Steps, Token Efficiency Rules

### Community 18 - "Community 18"
Cohesion: 0.06
Nodes (31): IconData, all, amountText, icon, iconFor, id, initialAmount, label (+23 more)

### Community 19 - "Community 19"
Cohesion: 0.50
Nodes (3): Debug Issue, Steps, Token Efficiency Rules

### Community 20 - "Community 20"
Cohesion: 0.50
Nodes (3): Explore Codebase, Steps, Token Efficiency Rules

### Community 21 - "Community 21"
Cohesion: 0.50
Nodes (3): Refactor Safely, Steps, Token Efficiency Rules

### Community 22 - "Community 22"
Cohesion: 0.06
Nodes (33): _addCustomTime, _amount, build, child, createState, _date, dispose, dose (+25 more)

### Community 23 - "Community 23"
Cohesion: 0.19
Nodes (10): Any, FlutterEngine, Int, Map, String, MainActivity, FlutterActivity, Intent (+2 more)

### Community 32 - "Community 32"
Cohesion: 0.07
Nodes (28): _changeSound, children, createState, didChangeAppLifecycleState, dispose, _exactAlarmStatus, initState, _load (+20 more)

### Community 33 - "Community 33"
Cohesion: 0.09
Nodes (23): _QuickTimeTile, _Section, _SummaryCard, _TypeTile, _CalendarCard, _DayDetails, _LegendDot, _StatTile (+15 more)

### Community 34 - "Community 34"
Cohesion: 0.14
Nodes (13): DateTime, data, docId, dose, DoseItem, DoseStatus, dueToday, isDaily (+5 more)

### Community 35 - "Community 35"
Cohesion: 0.14
Nodes (13): build, _buildCard, createState, initState, _logs, _reminders, service, _windowDays (+5 more)

### Community 36 - "Community 36"
Cohesion: 0.22
Nodes (9): initState, didChangeDependencies, build, build, SettingsScreen, _SettingsScreenState, _signOut, AuthService (+1 more)

### Community 37 - "Community 37"
Cohesion: 0.67
Nodes (3): build, _openAddReminderDialog, MaterialPageRoute

### Community 38 - "Community 38"
Cohesion: 0.67
Nodes (3): ElasticRefresh, _ElasticRefreshState, SingleTickerProviderStateMixin

## Knowledge Gaps
- **336 isolated node(s):** `uvx`, `flutter_export_environment.sh script`, `+registerWithRegistry`, `_requestNotificationPermission`, `main` (+331 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **9 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `RegisterGeneratedPlugins()` connect `Community 1` to `Community 4`?**
  _High betweenness centrality (0.170) - this node is a cross-community bridge._
- **Why does `FlutterWindow` connect `Community 0` to `Community 1`?**
  _High betweenness centrality (0.168) - this node is a cross-community bridge._
- **Are the 4 inferred relationships involving `MessageHandler` (e.g. with `Destroy` and `GetClientArea`) actually correct?**
  _`MessageHandler` has 4 INFERRED edges - model-reasoned connections that need verification._
- **What connects `uvx`, `Intercept NOTIFY_DEBUGGER_ABOUT_RX_PAGES and touch the pages.`, `flutter_export_environment.sh script` to the rest of the system?**
  _337 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Community 0` be split into smaller, more focused modules?**
  _Cohesion score 0.0597567424643046 - nodes in this community are weakly interconnected._
- **Should `Community 1` be split into smaller, more focused modules?**
  _Cohesion score 0.07661290322580645 - nodes in this community are weakly interconnected._
- **Should `Community 2` be split into smaller, more focused modules?**
  _Cohesion score 0.1 - nodes in this community are weakly interconnected._