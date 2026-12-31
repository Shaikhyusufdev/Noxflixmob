import 'dart:async';
import 'package:flutter/material.dart';
import '../services/tv_link_service.dart';
import '../services/api_service.dart';
import '../ani/ani_api.dart';

/// List ki ek entry: ya to ok.ru film, ya ANI title
class _Item {
  final String title, poster;
  final TvFilm? film;
  final AniMedia? ani;
  _Item(this.title, this.poster, {this.film, this.ani});
  bool get isAni => ani != null;
}

class TvRemoteScreen extends StatefulWidget {
  const TvRemoteScreen({super.key});
  @override
  State<TvRemoteScreen> createState() => _TvRemoteScreenState();
}

class _TvRemoteScreenState extends State<TvRemoteScreen> {
  Map<String, dynamic>? st;
  Timer? t;
  List<_Item> items = [];
  String q = '';
  int mode = 0; // 0 = All, 1 = Films, 2 = ANI
  double? seekDrag, volDrag, volLocal;
  int miss = 0;
  String? err;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    _loadFilms();
  }

  Future<void> _loadFilms() async {
    var okItems = <_Item>[];
    var aniItems = <_Item>[];
    try {
      final all = await ApiService.getFilms();
      okItems = all
          .where((x) => x.type == 'film')
          .map((x) => _Item(
        x.title,
        x.thumbnailUrl,
        film: TvFilm(x.title, x.thumbnailUrl, 'https://ok.ru/videoembed/${x.okRuVideoId}'),
      ))
          .toList()
          .reversed
          .toList();
    } catch (_) {}
    try {
      final a = await AniApi.titles(); // newest-first
      aniItems = a.map((m) => _Item(m.title, m.poster ?? '', ani: m)).toList();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      items = [...aniItems, ...okItems];
      err = items.isEmpty ? 'Films load nahi hui' : null;
      loading = false;
    });
  }

  Future<void> _poll() async {
    final s = await TvLinkService.state();
    if (!mounted) return;
    setState(() {
      if (s == null) {
        miss++;
      } else {
        miss = 0;
        st = s;
        if (volDrag == null && s['vol'] is num) volLocal = (s['vol'] as num).toDouble();
      }
    });
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  String _fmt(num s) {
    final x = s.round();
    final h = x ~/ 3600, m = (x % 3600) ~/ 60, sec = x % 60;
    final mm = m.toString().padLeft(2, '0'), ss = sec.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$m:$ss';
  }

  void _send(String type, [dynamic v]) => TvLinkService.send(type, v);

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t), duration: const Duration(seconds: 1)));
  }

  /// ANI series: season + episode chuno. Fail ho to title ke season_eps / episodes se.
  /// Return: [season, episode] ya null
  Future<List<int>?> _pickEpisode(AniMedia m) async {
    final seasons = <int, List<int>>{};
    try {
      final l = await AniApi.episodes(m.id);
      for (final e in l) {
        (seasons[e.season] ??= []).add(e.ep);
      }
      seasons.forEach((k, v) => v.sort());
    } catch (_) {}
    if (seasons.isEmpty) {
      final se = m.seasonEps;
      final n = se?.length ?? m.seasons ?? 1;
      for (var s = 1; s <= (n < 1 ? 1 : n); s++) {
        final c = (se != null && s <= se.length) ? se[s - 1] : (m.episodes ?? 24);
        seasons[s] = List.generate(c < 0 ? 0 : c, (i) => i + 1);
      }
    }
    if (!mounted) return null;
    final keys = seasons.keys.toList()..sort();
    var cur = keys.first;
    return showModalBottomSheet<List<int>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final eps = seasons[cur] ?? <int>[];
        return SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.6,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(m.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final s in keys)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text('Season $s'),
                          selected: s == cur,
                          onSelected: (_) => setS(() => cur = s),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 64, mainAxisSpacing: 8, crossAxisSpacing: 8),
                  itemCount: eps.length,
                  itemBuilder: (_, i) => OutlinedButton(
                    style: OutlinedButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => Navigator.pop(ctx, [cur, eps[i]]),
                    child: Text('${eps[i]}'),
                  ),
                ),
              ),
            ]),
          ),
        );
      }),
    );
  }

  Future<void> _play(_Item i) async {
    if (!i.isAni) {
      _send('play', i.film!.toJson());
      _snack('TV par chala rahe: ${i.title}');
      return;
    }
    final m = i.ani!;
    if (!m.isTv) {
      TvLinkService.playAni(m);
      _snack('TV par chala rahe: ${i.title}');
      return;
    }
    final pick = await _pickEpisode(m);
    if (pick == null) return;
    TvLinkService.playAni(m, season: pick[0], episode: pick[1]);
    _snack('TV par chala rahe: ${i.title} S${pick[0]} E${pick[1]}');
  }

  @override
  Widget build(BuildContext context) {
    final playerOn = st?['screen'] == 'player';
    final aniOn = playerOn && st?['ani'] == true;
    // ANI embed me TV se play/pause/seek control nahi hota
    final ctl = !(aniOn && st?['ctl'] == false);
    final playing = st?['playing'] == true;
    final pos = ((st?['pos'] ?? 0) as num).toDouble();
    final dur = ((st?['dur'] ?? 0) as num).toDouble();
    final vol = (volDrag ?? volLocal ?? 50.0).clamp(0.0, 100.0);
    final maxSeek = dur > 0 ? dur : 1.0;
    final shown = items.where((f) {
      if (mode == 1 && f.isAni) return false;
      if (mode == 2 && !f.isAni) return false;
      return f.title.toLowerCase().contains(q.toLowerCase());
    }).toList();

    String status;
    if (miss > 8) {
      status = 'TV se jawab nahi aa raha...';
    } else if (playerOn) {
      status = '${st?['title']}';
    } else if (st == null) {
      status = 'TV connected. Neeche se film chuno';
    } else {
      status = 'TV home par hai';
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('TV Remote'),
        actions: [
          IconButton(
            icon: const Icon(Icons.link_off),
            tooltip: 'Disconnect',
            onPressed: () async {
              await TvLinkService.disconnect();
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ],
      ),
      body: Column(children: [
        Card(
          margin: const EdgeInsets.all(12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              Text(status,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  textAlign: TextAlign.center),
              if (!ctl)
                const Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Text(
                    'ANI embed server: play/pause/seek TV se nahi chalte. Episode aur server badal sakte ho.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: Colors.white60),
                  ),
                ),
              // ---- Seek ----
              Slider(
                value: (seekDrag ?? pos).clamp(0.0, maxSeek),
                max: maxSeek,
                onChanged: ctl ? (v) => setState(() => seekDrag = v) : null,
                onChangeEnd: ctl
                    ? (v) {
                  _send('seekTo', v.round());
                  setState(() => seekDrag = null);
                }
                    : null,
              ),
              if (ctl) Text('${_fmt(seekDrag ?? pos)} / ${_fmt(dur)}'),
              // ---- Transport ----
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(
                    iconSize: 36,
                    icon: const Icon(Icons.replay_10),
                    onPressed: ctl ? () => _send('seek', -10) : null),
                IconButton(
                  iconSize: 58,
                  icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_filled),
                  onPressed: ctl ? () => _send(playing ? 'pause' : 'resume') : null,
                ),
                IconButton(
                    iconSize: 36,
                    icon: const Icon(Icons.forward_10),
                    onPressed: ctl ? () => _send('seek', 10) : null),
                IconButton(iconSize: 30, icon: const Icon(Icons.home), onPressed: () => _send('home')),
              ]),
              // ---- ANI: episode + server ----
              if (aniOn)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (st?['tv'] == true)
                    IconButton(
                        iconSize: 34,
                        tooltip: 'Previous episode',
                        icon: const Icon(Icons.skip_previous),
                        onPressed: () => _send('prev')),
                  TextButton.icon(
                    onPressed: () => _send('server'),
                    icon: const Icon(Icons.dns_rounded, size: 18),
                    label: Text('Server: ${st?['server'] ?? ''}'),
                  ),
                  if (st?['tv'] == true)
                    IconButton(
                        iconSize: 34,
                        tooltip: 'Next episode',
                        icon: const Icon(Icons.skip_next),
                        onPressed: () => _send('next')),
                ]),
              // ---- Volume ----
              Row(children: [
                IconButton(icon: const Icon(Icons.volume_down), onPressed: () => _send('volDown')),
                Expanded(
                  child: Slider(
                    value: vol,
                    max: 100,
                    onChanged: (v) => setState(() => volDrag = v),
                    onChangeEnd: (v) {
                      _send('volume', v.round());
                      setState(() {
                        volLocal = v;
                        volDrag = null;
                      });
                    },
                  ),
                ),
                IconButton(icon: const Icon(Icons.volume_up), onPressed: () => _send('volUp')),
              ]),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Film search karo, TV par chalao'),
            onChanged: (v) => setState(() => q = v),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(children: [
            for (final e in const [(0, 'All'), (1, 'Films'), (2, 'ANI')])
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(e.$2),
                  selected: mode == e.$1,
                  onSelected: (_) => setState(() => mode = e.$1),
                ),
              ),
          ]),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : err != null
              ? Center(child: Text(err!))
              : ListView.builder(
            itemCount: shown.length,
            itemBuilder: (_, i) {
              final f = shown[i];
              return ListTile(
                leading: f.poster.isEmpty
                    ? const Icon(Icons.movie)
                    : Image.network(f.poster,
                    width: 40, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.movie)),
                title: Text(f.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: f.isAni ? Text(f.ani!.isTv ? 'ANI · TV Series' : 'ANI · Movie') : null,
                trailing: const Icon(Icons.tv),
                onTap: () => _play(f),
              );
            },
          ),
        ),
      ]),
    );
  }
}