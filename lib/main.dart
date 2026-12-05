import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _kDeep = Color(0xFF1B4332);
const _kMid = Color(0xFF2D6A4F);
const _kLeaf = Color(0xFF40916C);
const _kSoft = Color(0xFFB7E4C7);
const _kPale = Color(0xFFD8F3DC);
const _kCream = Color(0xFFF1FAEE);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: _kCream,
    systemNavigationBarIconBrightness: Brightness.dark,
  ));
  runApp(const CucumberApp());
}

class CucumberApp extends StatelessWidget {
  const CucumberApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'حاسبة الخيار',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: _kLeaf),
        scaffoldBackgroundColor: _kDeep,
      ),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: const CalcPage(),
    );
  }
}

// ───────────────────────── Expression engine ─────────────────────────

class CalcError implements Exception {
  final String msg;
  CalcError(this.msg);
}

bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

class _Parser {
  final String s;
  int i = 0;
  _Parser(this.s);

  double parse() {
    final v = _expr();
    if (i < s.length) throw CalcError('تعبير غير صالح');
    return v;
  }

  double _expr() {
    var v = _term();
    while (i < s.length && (s[i] == '+' || s[i] == '−')) {
      final op = s[i++];
      final start = i;
      var r = _term();
      // 200 + 10%  =>  200 + (200 × 10%)
      if (RegExp(r'^[0-9.]+%$').hasMatch(s.substring(start, i))) {
        r = v * r;
      }
      v = op == '+' ? v + r : v - r;
    }
    return v;
  }

  double _term() {
    var v = _unary();
    while (i < s.length) {
      final c = s[i];
      if (c == '×' || c == '÷') {
        i++;
        final r = _unary();
        if (c == '×') {
          v *= r;
        } else {
          if (r == 0) throw CalcError('لا يمكن القسمة على صفر');
          v /= r;
        }
      } else if (c == '(') {
        v *= _unary();
      } else {
        break;
      }
    }
    return v;
  }

  double _unary() {
    if (i < s.length && s[i] == '−') {
      i++;
      return -_unary();
    }
    if (i < s.length && s[i] == '+') {
      i++;
      return _unary();
    }
    return _postfix();
  }

  double _postfix() {
    var v = _primary();
    while (i < s.length && s[i] == '%') {
      i++;
      v /= 100;
    }
    return v;
  }

  double _primary() {
    if (i >= s.length) throw CalcError('تعبير غير مكتمل');
    if (s[i] == '(') {
      i++;
      final v = _expr();
      if (i >= s.length || s[i] != ')') throw CalcError('قوس غير مغلق');
      i++;
      return v;
    }
    final st = i;
    while (i < s.length && (_isDigit(s[i]) || s[i] == '.')) {
      i++;
    }
    if (st == i) throw CalcError('تعبير غير صالح');
    final v = double.tryParse(s.substring(st, i));
    if (v == null) throw CalcError('رقم غير صالح');
    return v;
  }
}

String _fmt(double v) {
  if (v.isNaN || v.isInfinite || v.abs() >= 1e21) {
    throw CalcError('الرقم كبير جداً');
  }
  var t = v.toStringAsFixed(10);
  if (t.contains('.')) {
    t = t.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  if (t == '-0' || t.isEmpty) t = '0';
  return t.replaceAll('-', '−');
}

String _eval(String raw) {
  var s = raw;
  while (s.isNotEmpty && '+−×÷('.contains(s[s.length - 1])) {
    s = s.substring(0, s.length - 1);
  }
  if (s.isEmpty) throw CalcError('');
  final open = '('.allMatches(s).length;
  final close = ')'.allMatches(s).length;
  if (open > close) s += ')' * (open - close);
  return _fmt(_Parser(s).parse());
}

// ───────────────────────── UI ─────────────────────────

class _Entry {
  final String expr;
  final String result;
  _Entry(this.expr, this.result);
}

class CalcPage extends StatefulWidget {
  const CalcPage({super.key});

  @override
  State<CalcPage> createState() => _CalcPageState();
}

class _CalcPageState extends State<CalcPage> {
  static const _ops = '+−×÷';
  static const _rows = <List<String>>[
    ['C', '(', ')', '⌫'],
    ['7', '8', '9', '÷'],
    ['4', '5', '6', '×'],
    ['1', '2', '3', '−'],
    ['0', '.', '%', '+'],
  ];

  String expr = '';
  String lastExpr = '';
  String? preview;
  String? error;
  bool done = false;
  final List<_Entry> history = [];

  // ── input logic ──

  String get _last => expr.isEmpty ? '' : expr[expr.length - 1];

  bool get _endsOperand =>
      expr.isNotEmpty && (_isDigit(_last) || _last == ')' || _last == '%');

  String get _token => RegExp(r'[0-9.]*$').stringMatch(expr) ?? '';

  void _press(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      error = null;
      if (k == 'C') {
        expr = '';
        lastExpr = '';
        done = false;
      } else if (k == '⌫') {
        done = false;
        if (expr.isNotEmpty) expr = expr.substring(0, expr.length - 1);
      } else if (k == '=') {
        _equals();
      } else if (k == '(') {
        _open();
      } else if (k == ')') {
        _close();
      } else if (k == '.') {
        _dot();
      } else if (k == '%') {
        _percent();
      } else if (_ops.contains(k)) {
        _op(k);
      } else {
        _digit(k);
      }
      _updatePreview();
    });
  }

  void _digit(String d) {
    if (done) {
      expr = '';
      done = false;
    }
    if (expr.length >= 60) return;
    if (_endsOperand && !_isDigit(_last)) expr += '×';
    if (_token == '0') expr = expr.substring(0, expr.length - 1);
    expr += d;
  }

  void _dot() {
    if (done) {
      expr = '';
      done = false;
    }
    if (expr.length >= 60) return;
    final tok = _token;
    if (tok.contains('.')) return;
    if (tok.isEmpty) {
      if (_endsOperand) expr += '×';
      expr += '0.';
    } else {
      expr += '.';
    }
  }

  void _op(String o) {
    done = false;
    if (expr.isEmpty) {
      if (o == '−') expr = '−';
      return;
    }
    if (_last == '(') {
      if (o == '−') expr += o;
      return;
    }
    if (_ops.contains(_last)) {
      final prev = expr.length > 1 ? expr[expr.length - 2] : '';
      if (prev == '' || prev == '(') return; // leading unary minus
      expr = expr.substring(0, expr.length - 1) + o;
      return;
    }
    if (expr.length >= 60) return;
    expr += o;
  }

  void _percent() {
    done = false;
    if (_endsOperand) expr += '%';
  }

  void _open() {
    if (done) {
      expr = '';
      done = false;
    }
    if (expr.length >= 60) return;
    if (expr.isNotEmpty && (_endsOperand || _last == '.')) expr += '×';
    expr += '(';
  }

  void _close() {
    done = false;
    final open = '('.allMatches(expr).length;
    final close = ')'.allMatches(expr).length;
    if (open > close && _endsOperand) expr += ')';
  }

  void _equals() {
    if (expr.isEmpty || done) return;
    try {
      final r = _eval(expr);
      if (r != expr) {
        history.insert(0, _Entry(expr, r));
        if (history.length > 50) history.removeLast();
      }
      lastExpr = expr;
      expr = r;
      done = true;
      preview = null;
    } on CalcError catch (e) {
      error = e.msg.isEmpty ? 'تعبير غير صالح' : e.msg;
    }
  }

  void _updatePreview() {
    preview = null;
    if (done || expr.isEmpty || error != null) return;
    final body = expr.startsWith('−') ? expr.substring(1) : expr;
    if (!RegExp(r'[+−×÷%(]').hasMatch(body)) return;
    try {
      final r = _eval(expr);
      if (r != expr) preview = r;
    } catch (_) {
      preview = null;
    }
  }

  void _copy() {
    if (error != null || expr.isEmpty) return;
    final text = (!done && preview != null) ? preview! : expr;
    Clipboard.setData(ClipboardData(text: text.replaceAll('−', '-')));
    HapticFeedback.mediumImpact();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('تم نسخ النتيجة 🥒'),
        duration: const Duration(milliseconds: 1200),
        behavior: SnackBarBehavior.floating,
        backgroundColor: _kMid,
      ));
  }

  void _showHistory() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _kCream,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    const Text('السجل',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: _kDeep)),
                    const Spacer(),
                    if (history.isNotEmpty)
                      TextButton.icon(
                        onPressed: () {
                          setState(() => history.clear());
                          Navigator.pop(ctx);
                        },
                        icon: const Icon(Icons.delete_outline, color: _kMid),
                        label: const Text('مسح',
                            style: TextStyle(color: _kMid)),
                      ),
                  ],
                ),
              ),
              if (history.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('لا توجد عمليات بعد 🥒',
                      style: TextStyle(fontSize: 16, color: _kMid)),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: history.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, color: _kSoft),
                    itemBuilder: (_, idx) {
                      final e = history[idx];
                      return ListTile(
                        title: Text(e.expr,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                fontSize: 16, color: _kLeaf)),
                        subtitle: Text('= ${e.result}',
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w600,
                                color: _kDeep)),
                        onTap: () {
                          setState(() {
                            lastExpr = e.expr;
                            expr = e.result;
                            done = true;
                            error = null;
                            preview = null;
                          });
                          Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  // ── widgets ──

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Expanded(flex: 10, child: _display()),
          Expanded(flex: 20, child: _keypad()),
        ],
      ),
    );
  }

  Widget _slice(double size) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: const _SlicePainter()),
      );

  Widget _line(String text, double size, Color color,
      {FontWeight weight = FontWeight.w400}) {
    return SizedBox(
      width: double.infinity,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerRight,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          textDirection: TextDirection.ltr,
          style: TextStyle(
              fontSize: size, color: color, fontWeight: weight, height: 1.15),
        ),
      ),
    );
  }

  Widget _display() {
    String small = '';
    String big;
    var bigSize = 58.0;
    var bigColor = Colors.white;
    if (error != null) {
      small = expr;
      big = error!;
      bigSize = 24;
      bigColor = const Color(0xFFFFC9C2);
    } else if (done) {
      small = lastExpr.isEmpty ? '' : '$lastExpr =';
      big = expr;
    } else if (preview != null) {
      small = expr;
      big = preview!;
    } else {
      big = expr.isEmpty ? '0' : expr;
    }

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [_kDeep, _kMid],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
              top: -45,
              left: -35,
              child: Opacity(opacity: 0.22, child: _slice(170))),
          Positioned(
              bottom: 24,
              right: -55,
              child: Opacity(opacity: 0.14, child: _slice(130))),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 16),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Text('🥒 حاسبة الخيار',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold)),
                      const Spacer(),
                      IconButton(
                        tooltip: 'السجل',
                        onPressed: _showHistory,
                        icon: const Icon(Icons.history_rounded,
                            color: _kPale, size: 28),
                      ),
                    ],
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onLongPress: _copy,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (small.isNotEmpty)
                              _line(small, 30, _kSoft.withAlpha(200)),
                            _line(big, bigSize, bigColor,
                                weight: FontWeight.w600),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _keypad() {
    return Container(
      decoration: const BoxDecoration(
        color: _kCream,
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
      child: SafeArea(
        top: false,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Column(
            children: [
              for (final row in _rows)
                Expanded(
                  child: Row(children: [for (final k in row) _btn(k)]),
                ),
              Expanded(child: Row(children: [_btn('=')])),
            ],
          ),
        ),
      ),
    );
  }

  Widget _btn(String k) {
    Color bg;
    Color fg;
    if (k == '=') {
      bg = _kMid;
      fg = Colors.white;
    } else if (_isDigit(k) || k == '.') {
      bg = Colors.white;
      fg = _kDeep;
    } else if ('+−×÷%'.contains(k)) {
      bg = _kPale;
      fg = _kMid;
    } else {
      bg = _kSoft;
      fg = _kDeep;
    }
    final radius = BorderRadius.circular(24);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Material(
          color: bg,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            onTap: () => _press(k),
            child: Center(
              child: k == '⌫'
                  ? Icon(Icons.backspace_outlined, color: fg, size: 26)
                  : Text(k,
                      style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w500,
                          color: fg)),
            ),
          ),
        ),
      ),
    );
  }
}

class _SlicePainter extends CustomPainter {
  const _SlicePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF95D5B2));
    canvas.drawCircle(c, r * 0.9, Paint()..color = _kPale);
    canvas.drawCircle(
      c,
      r * 0.66,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.04
        ..color = _kSoft,
    );
    final seed = Paint()..color = const Color(0xFF52B788);
    for (var k = 0; k < 9; k++) {
      final a = k * 2 * math.pi / 9;
      final p = c + Offset(math.cos(a), math.sin(a)) * (r * 0.42);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(a);
      canvas.drawOval(
        Rect.fromCenter(
            center: Offset.zero, width: r * 0.24, height: r * 0.1),
        seed,
      );
      canvas.restore();
    }
    canvas.drawCircle(c, r * 0.1, Paint()..color = _kSoft);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
