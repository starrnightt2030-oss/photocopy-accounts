import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../services/auth_service.dart';
import 'add_batch_screen.dart';
import 'home_screen.dart';
import 'lock_screen.dart';
import 'print_shop_screen.dart';
import 'reports_screen.dart';
import 'teachers_screen.dart';

/// Main tabs with the curved navy bottom bar and the floating "add batch" button.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  static void switchTab(BuildContext context, int index) => context.findAncestorStateOfType<_HomeShellState>()?.select(index);

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;

  /// The print shop tab holds costs, so it asks for the PIN or fingerprint
  /// every time it is opened, and locks again when you leave it.
  static const _shopTab = 2;
  bool _shopUnlocked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  DateTime? _pausedAt;

  /// Leaving the app for more than 30 seconds closes the print shop tab.
  /// Pauses caused by the fingerprint prompt itself are ignored, otherwise
  /// the tab would lock again right after a successful fingerprint.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = AuthService.promptActive ? null : DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      if (_index == _shopTab && away > const Duration(seconds: 30)) {
        setState(() {
          _shopUnlocked = false;
          _index = 0;
        });
      }
    }
  }

  bool _asking = false;

  Future<void> select(int i) async {
    if (i == _index || _asking) return;
    if (i == _shopTab && !_shopUnlocked) {
      _asking = true;
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (c) => LockScreen(onUnlocked: () => Navigator.pop(c, true))),
      );
      _asking = false;
      if (ok != true || !mounted) return;
      _shopUnlocked = true;
    }
    setState(() {
      if (i != _shopTab) _shopUnlocked = false;
      _index = i;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: IndexedStack(index: _index, children: [
        const HomeScreen(),
        const TeachersScreen(),
        // Not built at all while locked, so nothing of it is in the tree.
        _shopUnlocked ? const PrintShopScreen() : const SizedBox.shrink(),
        const ReportsScreen(),
      ]),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.ground, width: 6),
          boxShadow: const [BoxShadow(color: Color(0x4D1D2B64), blurRadius: 20, offset: Offset(0, 10))],
        ),
        child: FloatingActionButton(
          heroTag: 'add-batch',
          tooltip: 'دفعة تصوير جديدة',
          backgroundColor: AppColors.teal,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const CircleBorder(),
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddBatchScreen())),
          child: const Icon(Icons.add_rounded, size: 30),
        ),
      ),
      bottomNavigationBar: _NavBar(index: _index, onTap: select),
    );
  }
}

class _NavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  const _NavBar({required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.home_outlined, Icons.home_rounded, 'الرئيسية'),
      (Icons.people_outline, Icons.people_rounded, 'المدرسين'),
      (Icons.print_outlined, Icons.print_rounded, 'المطبعة'),
      (Icons.insert_chart_outlined, Icons.insert_chart_rounded, 'التقارير'),
    ];
    Widget item(int i) {
      final (icon, active, label) = items[i];
      final on = i == index;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          label: label,
          child: InkResponse(
            onTap: () => onTap(i),
            child: SizedBox(
              height: 64,
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(on ? active : icon, color: on ? Colors.white : const Color(0xFFAEB9E0), size: 24),
                const SizedBox(height: 3),
                Text(label, style: TextStyle(fontSize: 11, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? Colors.white : const Color(0xFFAEB9E0))),
                const SizedBox(height: 3),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: on ? 5 : 0,
                  height: 5,
                  decoration: const BoxDecoration(color: AppColors.teal, shape: BoxShape.circle),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      child: BottomAppBar(
        color: AppColors.navy,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        height: 72,
        shape: const CircularNotchedRectangle(),
        notchMargin: 6,
        child: Row(children: [item(0), item(1), const SizedBox(width: 76), item(2), item(3)]),
      ),
    );
  }
}
