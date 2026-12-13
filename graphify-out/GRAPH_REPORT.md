# Graph Report - medi_alert  (2026-12-13)

## Corpus Check
- 56 files · ~59,879 words
- Verdict: corpus is large enough that graph structure adds value.

## Summary
- 313 nodes · 407 edges · 32 communities (25 shown, 7 thin omitted)
- Extraction: 96% EXTRACTED · 4% INFERRED · 0% AMBIGUOUS · INFERRED: 18 edges (avg confidence: 0.8)
- Token cost: 0 input · 0 output

## Graph Freshness
- Built from commit: `84fc8609`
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

## God Nodes (most connected - your core abstractions)
1. `Win32Window` - 22 edges
2. `AuthService` - 13 edges
3. `MessageHandler` - 12 edges
4. `FlutterWindow` - 10 edges
5. `Create` - 10 edges
6. `WndProc` - 10 edges
7. `MessageHandler` - 9 edges
8. `OnCreate` - 7 edges
9. `WindowClassRegistrar` - 7 edges
10. `Destroy` - 7 edges

## Surprising Connections (you probably didn't know these)
- `Create` --references--> `size`  [EXTRACTED]
  windows/runner/win32_window.h → lib/screens/home_screen.dart
- `OnCreate` --calls--> `RegisterPlugins()`  [INFERRED]
  windows/runner/flutter_window.h → windows/flutter/generated_plugin_registrant.cc
- `wWinMain()` --calls--> `CreateAndAttachConsole()`  [INFERRED]
  windows/runner/main.cpp → windows/runner/utils.cpp
- `Win32Window::Win32Window()` --calls--> `Destroy`  [INFERRED]
  windows/runner/win32_window.cpp → windows/runner/win32_window.h
- `build` --references--> `AuthService`  [EXTRACTED]
  lib/screens/history_screen.dart → lib/services/auth_service.dart

## Import Cycles
- None detected.

## Communities (32 total, 7 thin omitted)

### Community 0 - "Community 0"
Cohesion: 0.10
Nodes (38): size, Point, RECT, OnCreate, OnDestroy, HWND, LPARAM, LRESULT (+30 more)

### Community 1 - "Community 1"
Cohesion: 0.10
Nodes (16): Any, Cocoa, Flutter, FlutterAppDelegate, FlutterMacOS, AppDelegate, Bool, RunnerTests (+8 more)

### Community 2 - "Community 2"
Cohesion: 0.10
Nodes (20): FlPluginRegistry, GApplication, gboolean, gchar, GObject, GtkApplication, fl_register_plugins(), main() (+12 more)

### Community 3 - "Community 3"
Cohesion: 0.09
Nodes (23): history_screen.dart, IconData, MediAlertApp, _appGradient, _confirmDelete, createState, gradient, GradientButton (+15 more)

### Community 4 - "Community 4"
Cohesion: 0.11
Nodes (18): cloud_firestore, firebase_auth, firebase_core, flutter_local_notifications, Foundation, GeneratedPluginRegistrant, +registerWithRegistry, _auth (+10 more)

### Community 5 - "Community 5"
Cohesion: 0.10
Nodes (18): FlutterPluginRegistry, FlutterViewController, RegisterGeneratedPlugins(), MainFlutterWindow, NSWindow, unique_ptr, DartProject, HWND (+10 more)

### Community 6 - "Community 6"
Cohesion: 0.17
Nodes (15): ChangeNotifier, build, HistoryScreen, _HistoryScreenState, build, didChangeDependencies, HomeScreen, _HomeScreenState (+7 more)

### Community 7 - "Community 7"
Cohesion: 0.14
Nodes (13): cancel, cancelAll, _details, init, _initialized, NotificationService, _plugin, scheduleOneOff (+5 more)

### Community 8 - "Community 8"
Cohesion: 0.24
Nodes (9): _In_, _In_opt_, vector, wWinMain(), string, wchar_t, CreateAndAttachConsole(), GetCommandLineArguments() (+1 more)

### Community 9 - "Community 9"
Cohesion: 0.18
Nodes (10): build, init, initializeApp, main, _requestNotificationPermission, package:firebase_core/firebase_core.dart, package:permission_handler/permission_handler.dart, screens/home_screen.dart (+2 more)

### Community 10 - "Community 10"
Cohesion: 0.18
Nodes (10): background_color, description, display, icons, name, orientation, prefer_related_applications, short_name (+2 more)

### Community 11 - "Community 11"
Cohesion: 0.20
Nodes (9): FirebaseFirestore, addReminder, _db, deleteReminder, getReminders, getRemindersSince, ReminderService, userId (+1 more)

### Community 12 - "Community 12"
Cohesion: 0.22
Nodes (8): createState, _formatDate, HistoryRange, _range, _rangeStart, _two, QuerySnapshot, ../services/reminder_service.dart

### Community 13 - "Community 13"
Cohesion: 0.29
Nodes (6): createState, emailController, passwordController, package:medi_alert/screens/home_screen.dart, package:provider/provider.dart, ../services/auth_service.dart

### Community 14 - "Community 14"
Cohesion: 0.47
Nodes (4): GeneratedPluginRegistrant, String, FlutterEngine, Keep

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
Cohesion: 0.40
Nodes (4): package:flutter/material.dart, package:flutter_test/flutter_test.dart, package:medi_alert/main.dart, main

### Community 19 - "Community 19"
Cohesion: 0.50
Nodes (3): Debug Issue, Steps, Token Efficiency Rules

### Community 20 - "Community 20"
Cohesion: 0.50
Nodes (3): Explore Codebase, Steps, Token Efficiency Rules

### Community 21 - "Community 21"
Cohesion: 0.50
Nodes (3): Refactor Safely, Steps, Token Efficiency Rules

## Knowledge Gaps
- **85 isolated node(s):** `uvx`, `flutter_export_environment.sh script`, `+registerWithRegistry`, `_requestNotificationPermission`, `main` (+80 more)
  These have ≤1 connection - possible missing edges or undocumented components.
- **7 thin communities (<3 nodes) omitted from report** — run `graphify query` to explore isolated nodes.

## Suggested Questions
_Questions this graph is uniquely positioned to answer:_

- **Why does `size` connect `Community 0` to `Community 3`?**
  _High betweenness centrality (0.148) - this node is a cross-community bridge._
- **Why does `Win32Window` connect `Community 0` to `Community 5`?**
  _High betweenness centrality (0.118) - this node is a cross-community bridge._
- **Are the 4 inferred relationships involving `MessageHandler` (e.g. with `Destroy` and `GetClientArea`) actually correct?**
  _`MessageHandler` has 4 INFERRED edges - model-reasoned connections that need verification._
- **Are the 2 inferred relationships involving `Create` (e.g. with `Destroy` and `UpdateTheme`) actually correct?**
  _`Create` has 2 INFERRED edges - model-reasoned connections that need verification._
- **What connects `uvx`, `Intercept NOTIFY_DEBUGGER_ABOUT_RX_PAGES and touch the pages.`, `flutter_export_environment.sh script` to the rest of the system?**
  _86 weakly-connected nodes found - possible documentation gaps or missing edges._
- **Should `Community 0` be split into smaller, more focused modules?**
  _Cohesion score 0.0975609756097561 - nodes in this community are weakly interconnected._
- **Should `Community 1` be split into smaller, more focused modules?**
  _Cohesion score 0.09846153846153846 - nodes in this community are weakly interconnected._