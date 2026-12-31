import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../widgets/glass_card.dart';
import '../widgets/glass_background.dart';
import '../ani/ani_home_screen.dart';
import 'home_screen.dart';
import 'search_screen.dart';
import 'downloads_screen.dart';
import 'settings_screen.dart';

/// Bottom bar wala main container: Home / Search / Downloads / ANI / Cato
/// (Settings ab Home ke top bar me TV icon ke paas hai)
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const int _tabCount = 5;
  int _index = 0;
  late final PageController _pageCtrl = PageController(initialPage: 0);
  // Tab tabhi banta hai jab pehli baar khulta hai (Search ka keyboard shuru mein na khule)
  final Set<int> _visited = {0};

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  void _goTo(int i) {
    if (i == _index) return;
    setState(() {
      _index = i;
      _visited.add(i);
    });
    _pageCtrl.animateToPage(
      i,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _page(int i) {
    if (!_visited.contains(i)) return const SizedBox.shrink();
    Widget child;
    switch (i) {
      case 0:
        child = const HomeScreen();
        break;
      case 1:
        child = const SearchScreen();
        break;
      case 2:
        child = const DownloadsScreen();
        break;
      case 3:
        child = const AniHomeScreen(); // NEW: Cato se pehle
        break;
      default:
        child = const SettingsScreen();
    }
    return _KeepAlivePage(child: child);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goTo(0);
      },
      child: GlassBackground(
        child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true, // content glass bar ke peeche tak jaye
        body: PageView.builder(
          controller: _pageCtrl,
          itemCount: _tabCount,
          physics: const BouncingScrollPhysics(),
          onPageChanged: (i) {
            FocusManager.instance.primaryFocus?.unfocus();
            setState(() {
              _index = i;
              _visited.add(i);
            });
          },
          itemBuilder: (_, i) => _page(i),
        ),
        bottomNavigationBar: _GlassNavBar(
          index: _index,
          onTap: _goTo,
        ),
        ),
      ),
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  final Widget child;
  const _KeepAlivePage({required this.child});
  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

/// Floating glass bottom bar: chune hue tab ke peeche neon pill slide karti hai.
class _GlassNavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;

  const _GlassNavBar({required this.index, required this.onTap});

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.search_rounded, Icons.search_rounded, 'Search'),
    (Icons.download_outlined, Icons.download_rounded, 'Downloads'),
    (Icons.movie_filter_outlined, Icons.movie_filter_rounded, 'ANI'),
    (Icons.settings_outlined, Icons.settings_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: GlassCard(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        padding: const EdgeInsets.all(6),
        borderRadius: BorderRadius.circular(30),
        opacity: 0.12,
        child: SizedBox(
          height: 56,
          child: Stack(
            children: [
              AnimatedAlign(
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutBack,
                alignment: Alignment(-1 + 2 * index / (_items.length - 1), 0),
                child: FractionallySizedBox(
                  widthFactor: 1 / _items.length,
                  heightFactor: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: AppTheme.neonGradient,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: AppTheme.neonGlow(),
                    ),
                  ),
                ),
              ),
              Row(
                children: List.generate(_items.length, (i) {
                  final (icon, activeIcon, label) = _items[i];
                  final sel = i == index;
                  final color = sel ? Colors.white : Colors.white60;
                  return Expanded(
                    child: Semantics(
                      button: true,
                      selected: sel,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onTap(i),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(sel ? activeIcon : icon,
                                color: color, size: 23),
                            const SizedBox(height: 2),
                            Text(
                              label,
                              maxLines: 1,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(fontSize: 11, color: color),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
