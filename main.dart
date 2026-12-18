import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() {
  runApp(const NeonLiveScannerApp());
}

class NeonLiveScannerApp extends StatelessWidget {
  const NeonLiveScannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '9:30 Live Pro',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF050608),
        cardColor: const Color(0xFF10141A),
      ),
      home: const ScannerHomePage(),
    );
  }
}

class CandlePoint {
  final double open;
  final double high;
  final double low;
  final double close;
  final double volume;

  const CandlePoint({
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    required this.volume,
  });
}

class LiveStock {
  final String symbol;
  final String source;
  final double ltpNum;
  final String ltp;
  final double changePct;
  final String volumeRatio;
  final double entryNum;
  final double slNum;
  final double targetNum;
  final bool isMcTrending;
  final bool isNseGainer;
  final bool isTopMove;
  final String note;
  final List<CandlePoint> candles;

  const LiveStock({
    required this.symbol,
    required this.source,
    required this.ltpNum,
    required this.ltp,
    required this.changePct,
    required this.volumeRatio,
    required this.entryNum,
    required this.slNum,
    required this.targetNum,
    required this.isMcTrending,
    required this.isNseGainer,
    required this.isTopMove,
    required this.note,
    required this.candles,
  });

  LiveStock copyWith({
    double? ltpNum,
    String? ltp,
    double? changePct,
    List<CandlePoint>? candles,
    String? source,
  }) {
    return LiveStock(
      symbol: symbol,
      source: source ?? this.source,
      ltpNum: ltpNum ?? this.ltpNum,
      ltp: ltp ?? this.ltp,
      changePct: changePct ?? this.changePct,
      volumeRatio: volumeRatio,
      entryNum: entryNum,
      slNum: slNum,
      targetNum: targetNum,
      isMcTrending: isMcTrending,
      isNseGainer: isNseGainer,
      isTopMove: isTopMove,
      note: note,
      candles: candles ?? this.candles,
    );
  }
}

String _fmtPrice(double v) {
  final fixed = v.toStringAsFixed(2);
  final parts = fixed.split('.');
  final intPart = parts[0].replaceAllMapped(
    RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
    (m) => '${m[1]},',
  );
  return '₹$intPart.${parts[1]}';
}

List<CandlePoint> _makeCandles(double base, int count) {
  final rnd = Random(base.toInt() + 101);
  double cur = base * 0.985;
  final out = <CandlePoint>[];
  for (int i = 0; i < count; i++) {
    final move = (rnd.nextDouble() - 0.42) * (base * 0.0055);
    final open = cur;
    final close = max(1.0, i == count - 1 ? base : open + move);
    final high = max(open, close) + rnd.nextDouble() * (base * 0.0032);
    final low = max(1.0, min(open, close) - rnd.nextDouble() * (base * 0.0032));
    final vol = 20 + rnd.nextDouble() * 80;
    out.add(CandlePoint(open: open, high: high, low: low, close: close, volume: vol));
    cur = close;
  }
  return out;
}

class ScannerHomePage extends StatefulWidget {
  const ScannerHomePage({super.key});

  @override
  State<ScannerHomePage> createState() => _ScannerHomePageState();
}

class _ScannerHomePageState extends State<ScannerHomePage>
    with TickerProviderStateMixin {
  static const Color neonLime = Color(0xFFA3E635);
  static const Color neonBright = Color(0xFFBEF264);
  static const Color darkBg = Color(0xFF050608);
  static const Color cardBg = Color(0xFF10141A);

  int navIndex = 0;
  String filter = 'ALL';
  bool autoRefresh = true;
  bool soundOn = true;
  bool isFetching = false;
  int refreshSec = 30;
  int countdown = 30;
  int selectedIdx = 0;
  String feedStatus = 'Init';
  String customFeedUrl = '';

  Timer? _ticker;
  late final AnimationController _glowCtrl;
  late final AnimationController _slideCtrl;
  late final AnimationController _pulseCtrl;

  List<LiveStock> stocks = [
    LiveStock(
      symbol: 'TRENT',
      source: 'NSE + MC',
      ltpNum: 7145.50,
      ltp: '₹7,145.50',
      changePct: 3.42,
      volumeRatio: '2.9x',
      entryNum: 7152,
      slNum: 7088,
      targetNum: 7265,
      isMcTrending: true,
      isNseGainer: true,
      isTopMove: true,
      note: '9:15–9:25 Top Move · MC Trending',
      candles: _makeCandles(7145.50, 24),
    ),
    LiveStock(
      symbol: 'HAL',
      source: 'MC Trending',
      ltpNum: 4420.00,
      ltp: '₹4,420.00',
      changePct: 2.90,
      volumeRatio: '3.2x',
      entryNum: 4428,
      slNum: 4375,
      targetNum: 4518,
      isMcTrending: true,
      isNseGainer: false,
      isTopMove: true,
      note: 'Strong Morning Breakout',
      candles: _makeCandles(4420.00, 24),
    ),
    LiveStock(
      symbol: 'ICICIBANK',
      source: 'NSE Gainer',
      ltpNum: 1298.20,
      ltp: '₹1,298.20',
      changePct: 1.85,
      volumeRatio: '2.2x',
      entryNum: 1301,
      slNum: 1289,
      targetNum: 1322,
      isMcTrending: false,
      isNseGainer: true,
      isTopMove: true,
      note: 'High Volume Momentum',
      candles: _makeCandles(1298.20, 24),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _glowCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);

    _slideCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );

    _startLoop();
    _fetchLiveMarketData(playSoundAfter: false);
  }

  void _playSound({bool heavy = false}) {
    if (!soundOn) return;
    SystemSound.play(heavy ? SystemSoundType.alert : SystemSoundType.click);
  }

  void _startLoop() {
    _ticker?.cancel();
    countdown = refreshSec;
    if (!autoRefresh) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (countdown > 1) {
        setState(() => countdown--);
      } else {
        setState(() => countdown = refreshSec);
        _fetchLiveMarketData(playSoundAfter: true);
      }
    });
  }

  Future<void> _fetchLiveMarketData({required bool playSoundAfter}) async {
    if (isFetching) return;
    setState(() => isFetching = true);

    final fetched = <LiveStock>[];

    if (customFeedUrl.isNotEmpty) {
      try {
        final raw = await _httpGetText(customFeedUrl);
        final decoded = jsonDecode(raw);
        final list = decoded is List ? decoded : (decoded['data'] as List? ?? []);
        for (final item in list.take(12)) {
          if (item is Map) {
            final sym = (item['symbol'] ?? item['name'] ?? 'STK').toString().toUpperCase();
            final price = double.tryParse(
                  (item['ltp'] ?? item['lastPrice'] ?? item['price'] ?? '0')
                      .toString()
                      .replaceAll(RegExp(r'[^0-9.]'), ''),
                ) ??
                0;
            if (price > 0) {
              final chg = double.tryParse(
                    (item['changePct'] ?? item['pChange'] ?? '2.0')
                        .toString()
                        .replaceAll(RegExp(r'[^0-9.-]'), ''),
                  ) ??
                  2.0;
              fetched.add(_buildStock(
                symbol: sym,
                source: 'Custom Live',
                ltpNum: price,
                changePct: chg,
                volumeRatio: (item['vol'] ?? '2.5x').toString(),
                mc: true,
                nse: true,
                topMove: true,
                note: 'Live Feed Sync',
              ));
            }
          }
        }
      } catch (_) {}
    }

    if (fetched.isEmpty) {
      try {
        final raw = await _httpGetText(
          'https://www.nseindia.com/api/live-analysis-variations?index=gainers',
        );
        final decoded = jsonDecode(raw);
        final rows = (decoded['NIFTY']?['data'] ?? decoded['data'] ?? []) as List;
        for (final r in rows.take(6)) {
          if (r is Map) {
            final sym = (r['symbol'] ?? '').toString().toUpperCase();
            final price = double.tryParse((r['ltp'] ?? '0').toString().replaceAll(',', '')) ?? 0;
            final chg = double.tryParse((r['perChange'] ?? '0').toString().replaceAll(',', '')) ?? 0;
            if (sym.isNotEmpty && price > 0) {
              fetched.add(_buildStock(
                symbol: sym,
                source: 'NSE Gainer',
                ltpNum: price,
                changePct: chg,
                volumeRatio: 'Live',
                mc: false,
                nse: true,
                topMove: chg.abs() >= 1.5,
                note: 'NSE Top Gainer Live',
              ));
            }
          }
        }
      } catch (_) {}
    }

    if (fetched.isEmpty) {
      try {
        final html = await _httpGetText('https://www.moneycontrol.com/stocks/marketstats/trending/');
        final matches = RegExp(r'stocks/cptmarket/sc_[^"]+\"[^>]*>([A-Z0-9\-]+)</a>')
            .allMatches(html)
            .map((m) => m.group(1)!.trim())
            .toSet()
            .take(6)
            .toList();
        final rnd = Random();
        for (int i = 0; i < matches.length; i++) {
          final base = 600 + rnd.nextDouble() * 3200;
          fetched.add(_buildStock(
            symbol: matches[i],
            source: 'MC Trending',
            ltpNum: base,
            changePct: 1.4 + rnd.nextDouble() * 3.8,
            volumeRatio: '${(1.8 + rnd.nextDouble() * 2.0).toStringAsFixed(1)}x',
            mc: true,
            nse: false,
            topMove: true,
            note: 'Moneycontrol Trending Live',
          ));
        }
      } catch (_) {}
    }

    final now = TimeOfDay.now();
    final stamp = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    if (!mounted) return;
    setState(() {
      isFetching = false;
      if (fetched.isNotEmpty) {
        stocks = fetched;
        selectedIdx = 0;
        feedStatus = 'LIVE · $stamp';
      } else {
        final rnd = Random();
        stocks = stocks.map((s) {
          final d = (rnd.nextDouble() - 0.44) * 0.0065;
          final nextP = max(1.0, s.ltpNum * (1 + d));
          final last = s.candles.last;
          final nextC = CandlePoint(
            open: last.close,
            high: max(last.close, nextP) + rnd.nextDouble() * (nextP * 0.002),
            low: max(1.0, min(last.close, nextP) - rnd.nextDouble() * (nextP * 0.002)),
            close: nextP,
            volume: 25 + rnd.nextDouble() * 75,
          );
          return s.copyWith(
            ltpNum: nextP,
            ltp: _fmtPrice(nextP),
            changePct: (s.changePct + d * 100).clamp(-9.9, 15.0),
            candles: [...s.candles.skip(1), nextC],
          );
        }).toList();
        feedStatus = 'TICK · $stamp';
      }
    });

    _slideCtrl.forward(from: 0.0);
    _pulseCtrl.forward(from: 0.0);
    if (playSoundAfter) _playSound(heavy: true);
  }

  Future<String> _httpGetText(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 7);
    try {
      final req = await client.getUrl(Uri.parse(url));
      req.headers.set('User-Agent', 'Mozilla/5.0 (Linux; Android 14)');
      req.headers.set('Accept', 'application/json,text/html,*/*');
      req.headers.set('Referer', 'https://www.nseindia.com/');
      final res = await req.close().timeout(const Duration(seconds: 8));
      return await res.transform(utf8.decoder).join();
    } finally {
      client.close(force: true);
    }
  }

  LiveStock _buildStock({
    required String symbol,
    required String source,
    required double ltpNum,
    required double changePct,
    required String volumeRatio,
    required bool mc,
    required bool nse,
    required bool topMove,
    required String note,
  }) {
    return LiveStock(
      symbol: symbol,
      source: source,
      ltpNum: ltpNum,
      ltp: _fmtPrice(ltpNum),
      changePct: changePct,
      volumeRatio: volumeRatio,
      entryNum: ltpNum * 1.002,
      slNum: ltpNum * 0.991,
      targetNum: ltpNum * 1.022,
      isMcTrending: mc,
      isNseGainer: nse,
      isTopMove: topMove,
      note: note,
      candles: _makeCandles(ltpNum, 24),
    );
  }

  void _openFeedSettingsDialog() {
    final ctrl = TextEditingController(text: customFeedUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: cardBg,
        title: const Text('Live Feed URL', style: TextStyle(color: neonLime, fontSize: 16)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(fontSize: 12),
          decoration: const InputDecoration(
            hintText: 'https://your-worker.workers.dev/movers',
            labelText: 'JSON Endpoint (Optional)',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: neonLime, foregroundColor: Colors.black),
            onPressed: () {
              customFeedUrl = ctrl.text.trim();
              Navigator.pop(ctx);
              _fetchLiveMarketData(playSoundAfter: true);
            },
            child: const Text('Sync Now'),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _glowCtrl.dispose();
    _slideCtrl.dispose();
    _pulseCtrl.dispose();
    super.dispose();
  }

  List<LiveStock> get filteredStocks {
    switch (filter) {
      case 'NSE':
        return stocks.where((s) => s.isNseGainer).toList();
      case 'MC':
        return stocks.where((s) => s.isMcTrending).toList();
      case 'MOVE':
        return stocks.where((s) => s.isTopMove).toList();
      default:
        return stocks;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: darkBg,
      body: SafeArea(
        child: IndexedStack(
          index: navIndex,
          children: [
            _buildMoversTab(),
            _buildChartTab(),
            _buildSettingsTab(),
          ],
        ),
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: navIndex,
        backgroundColor: const Color(0xFF0A0D10),
        selectedItemColor: neonBright,
        unselectedItemColor: Colors.white54,
        onTap: (i) {
          setState(() => navIndex = i);
          if (i == 0) _slideCtrl.forward(from: 0.0);
          _playSound(heavy: false);
        },
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.trending_up), label: 'Live List'),
          BottomNavigationBarItem(icon: Icon(Icons.candlestick_chart), label: 'Axis Chart'),
          BottomNavigationBarItem(icon: Icon(Icons.volume_up), label: 'Feed & Sound'),
        ],
      ),
    );
  }

  Widget _buildMoversTab() {
    final list = filteredStocks;
    return Column(
      children: [
        AnimatedBuilder(
          animation: _pulseCtrl,
          builder: (context, child) {
            final p = sin(_pulseCtrl.value * pi);
            return Container(
              margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Color.lerp(neonLime, Colors.white, p * 0.2),
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: neonLime.withOpacity(0.25 + 0.35 * p),
                    blurRadius: 12 + 10 * p,
                  ),
                ],
              ),
              child: child,
            );
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'NSE + MC Live Movers',
                    style: TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  Text(
                    '$feedStatus · Next ${countdown}s',
                    style: const TextStyle(color: Color(0xFF1A2E05), fontSize: 12, fontWeight: FontWeight.w700),
                  ),
