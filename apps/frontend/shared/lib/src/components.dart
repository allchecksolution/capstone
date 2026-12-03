part of '../allcheck_ui.dart';

/// Whether side-by-side controls should stack to keep their words whole.
bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 11.5;

/// A column with one gap between children, so spacing never depends on which
/// widgets happen to be next to each other.
Widget _gapped(List<Widget> children, {double gap = _Space.md}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (var i = 0; i < children.length; i++) ...[
      if (i > 0) SizedBox(height: gap),
      children[i],
    ],
  ],
);

/// Rows of one record, separated by hairlines.
Widget _divided(List<Widget> rows) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (var i = 0; i < rows.length; i++) ...[
      if (i > 0) const Divider(height: 25),
      rows[i],
    ],
  ],
);

const _panelShape = RoundedRectangleBorder(
  side: BorderSide(color: _Brand.line),
  borderRadius: BorderRadius.all(Radius.circular(_Corner.panel)),
);

/// A white surface that groups related content.
class _Panel extends StatelessWidget {
  const _Panel({
    this.title,
    this.gap = _Space.md,
    this.padding = const EdgeInsets.all(_Space.xl),
    required this.children,
  });

  final String? title;
  final double gap;
  final EdgeInsets padding;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: _Brand.surface,
    shape: _panelShape,
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: padding,
      child: _gapped(gap: gap, [
        if (title case final title?)
          Text(title, style: Theme.of(context).textTheme.titleMedium),
        ...children,
      ]),
    ),
  );
}

/// Edge-to-edge rows such as menus and switches inside one surface.
class _Group extends StatelessWidget {
  const _Group(this.rows);

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Material(
    color: _Brand.surface,
    shape: _panelShape,
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(indent: _Space.lg, endIndent: _Space.lg),
          rows[i],
        ],
      ],
    ),
  );
}

/// Starts a new block on a page; the extra top space separates it.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: _Space.md),
    child: Text(title, style: Theme.of(context).textTheme.titleMedium),
  );
}

/// A name on the left and its count on the right.
class _CountRow extends StatelessWidget {
  const _CountRow(this.label, this.count);

  final String label;
  final String count;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: _Space.md),
      Text(count, style: Theme.of(context).textTheme.titleMedium),
    ],
  );
}

/// A field name above its value.
class _InfoRow extends StatelessWidget {
  const _InfoRow(
    this.label,
    this.value, {
    this.selectable = false,
    this.trailing,
  });

  final String label;
  final String value;
  final bool selectable;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: type.labelMedium),
        const SizedBox(height: _Space.xs),
        if (selectable)
          SelectableText(value, style: type.bodyLarge)
        else
          Text(value, style: type.bodyLarge),
      ],
    );
    if (trailing == null) return body;
    return Row(
      children: [
        Expanded(child: body),
        const SizedBox(width: _Space.sm),
        trailing!,
      ],
    );
  }
}

enum _Tone { info, success, warning, danger, neutral }

/// Statuses arrive as Korean labels from several sources, so the color follows
/// the words. Order matters: "승인 대기" is waiting, a bare "대기" is ready.
_Tone _toneFor(String status) {
  bool has(List<String> words) => words.any(status.contains);
  if (has(['실패', '반려', '취소', '만료', '알 수 없음'])) return _Tone.danger;
  if (has([
    '재방문',
    '후속',
    '승인 대기',
    '검토 대기',
    '접수 대기',
    '응답 대기',
    '배차 대기',
    '전송 대기',
    '분석 중',
    '미배정',
    '남은 시간',
  ])) {
    return _Tone.warning;
  }
  if (has(['탈퇴', '휴식', '거절', '비활성', '마감', '종료'])) return _Tone.neutral;
  if (has(['완료', '활성', '수락', '대기'])) return _Tone.success;
  return _Tone.info;
}

(Color, Color) _toneColors(_Tone tone) => switch (tone) {
  _Tone.info => (_Brand.mist, _Brand.blue),
  _Tone.success => (_Brand.successSoft, _Brand.success),
  _Tone.warning => (_Brand.warningSoft, _Brand.warning),
  _Tone.danger => (_Brand.dangerSoft, _Brand.danger),
  _Tone.neutral => (const Color(0xffecf0f6), _Brand.muted),
};

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.label) : tone = null, dot = true;

  /// A category such as the work type, which carries no status color.
  const _StatusPill.tag(this.label) : tone = _Tone.info, dot = false;

  final String label;
  final _Tone? tone;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = _toneColors(tone ?? _toneFor(label));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: foreground,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.labelSmall!.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

/// The water drop shared by both logos.
class _Drop extends StatelessWidget {
  const _Drop({required this.width, required this.color});

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size(width, width * 1.34),
      painter: _DropPainter(color),
    ),
  );
}

class _DropPainter extends CustomPainter {
  const _DropPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width, height = size.height;
    final radius = width / 2;
    final middle = height - radius;
    final path = Path()
      ..moveTo(radius, 0)
      ..cubicTo(
        radius + width * .14,
        height * .2,
        width,
        middle - radius * .7,
        width,
        middle,
      )
      ..arcToPoint(Offset(0, middle), radius: Radius.circular(radius))
      ..cubicTo(
        0,
        middle - radius * .7,
        radius - width * .14,
        height * .2,
        radius,
        0,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_DropPainter oldDelegate) => oldDelegate.color != color;
}

/// Work progress drawn from the two logos: finished steps are checked off like
/// the clipboard, and the step in progress is marked with the water drop.
class _CheckRail extends StatelessWidget {
  const _CheckRail({
    required this.steps,
    required this.current,
    this.attention = false,
  });

  final List<String> steps;

  /// Index of the step in progress; `steps.length` means all are finished.
  final int current;
  final bool attention;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final done = Theme.of(context).colorScheme.primary;
    Widget line(Color? color) =>
        Container(height: 3, color: color ?? Colors.transparent);
    Widget marker(int index) {
      if (index < current) {
        return Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(color: done, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, size: 18, color: Colors.white),
        );
      }
      if (index == current) {
        return Stack(
          alignment: Alignment.bottomCenter,
          children: [
            _Drop(width: 26, color: attention ? _Brand.warning : _Brand.azure),
            Container(
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(bottom: 8.5),
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ],
        );
      }
      return Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: _Brand.surface,
          shape: BoxShape.circle,
          border: Border.all(color: _Brand.lineStrong, width: 2),
        ),
      );
    }

    return Semantics(
      container: true,
      label: current >= steps.length
          ? '모든 단계 완료'
          : '전체 ${steps.length}단계 중 ${current + 1}번째',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < steps.length; i++)
            Expanded(
              child: Column(
                children: [
                  SizedBox(
                    height: 36,
                    child: Row(
                      children: [
                        Expanded(
                          child: line(
                            i == 0
                                ? null
                                : i <= current
                                ? done
                                : _Brand.line,
                          ),
                        ),
                        marker(i),
                        Expanded(
                          child: line(
                            i == steps.length - 1
                                ? null
                                : i < current
                                ? done
                                : _Brand.line,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    steps[i],
                    textAlign: TextAlign.center,
                    style: type.labelSmall!.copyWith(
                      fontWeight: i == current
                          ? FontWeight.w800
                          : FontWeight.w700,
                      color: i <= current ? _Brand.navy : _Brand.muted,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

const _workSteps = ['배정', '이동', '도착', '작업', '완료'];

/// The solid brand block at the top of a home or status page.
class _Hero extends StatelessWidget {
  const _Hero({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.primary,
    borderRadius: BorderRadius.circular(_Corner.hero),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        const Positioned(
          right: -24,
          top: -34,
          child: _Drop(width: 128, color: Color(0x1cffffff)),
        ),
        Padding(
          padding: const EdgeInsets.all(_Space.xxl),
          child: SizedBox(width: double.infinity, child: _gapped(children)),
        ),
      ],
    ),
  );
}

/// Icon, destination and chevron: the content of a navigation button.
class _TileLabel extends StatelessWidget {
  const _TileLabel(this.icon, this.title);

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 22),
      const SizedBox(width: 14),
      Expanded(child: Text(title, textAlign: TextAlign.start)),
      const SizedBox(width: _Space.sm),
      const Icon(Icons.chevron_right_rounded, size: 22),
    ],
  );
}

const _tilePadding = EdgeInsets.symmetric(horizontal: 18, vertical: _Space.lg);

/// A tappable summary of one record.
class _ListCard extends StatelessWidget {
  const _ListCard({
    required this.title,
    this.lines = const [],
    this.status,
    this.leading,
    this.footer,
    this.onTap,
  });

  final String title;
  final List<Widget> lines;
  final Widget? status;
  final Widget? leading;
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: _Brand.surface,
    shape: _panelShape,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            if (leading case final leading?) ...[
              leading,
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (status case final status?) ...[
                    status,
                    const SizedBox(height: 10),
                  ],
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  for (final line in lines) ...[
                    const SizedBox(height: _Space.xs),
                    line,
                  ],
                  if (footer case final footer?) ...[
                    const SizedBox(height: _Space.md),
                    footer,
                  ],
                ],
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: _Space.sm),
              const Icon(Icons.chevron_right_rounded, color: _Brand.muted),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Secondary facts under a title, with an icon naming the kind of fact.
class _MetaLine extends StatelessWidget {
  const _MetaLine(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Icon(icon, size: 16, color: _Brand.muted),
      ),
      const SizedBox(width: 6),
      Expanded(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
    ],
  );
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CircleAvatar(
      radius: 22,
      backgroundColor: _Brand.mist,
      foregroundColor: _Brand.navy,
      child: name.isEmpty
          ? const Icon(Icons.person_outline_rounded)
          : Text(
              name.characters.first,
              style: Theme.of(context).textTheme.titleMedium,
            ),
    ),
  );
}

/// One figure with the name of what it counts.
class _Figure extends StatelessWidget {
  const _Figure(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(height: _Space.xs),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(value, style: Theme.of(context).textTheme.displaySmall),
      ),
    ],
  );
}

/// A figure on its own surface.
class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => _Panel(
    padding: const EdgeInsets.all(_Space.lg),
    children: [_Figure(label, value)],
  );
}

/// A few related counts in equal columns inside one panel.
Widget _figures(Map<String, String> values) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    for (final entry in values.entries)
      Expanded(child: _Figure(entry.key, entry.value)),
  ],
);

/// As many equal columns as fit, never narrower than [minWidth].
class _AutoGrid extends StatelessWidget {
  const _AutoGrid({required this.children, this.minWidth = 140});

  final List<Widget> children;
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = _Space.md;
      final columns = math.max(
        1,
        math.min(
          children.length,
          (constraints.maxWidth + gap) ~/ (minWidth + gap),
        ),
      );
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final child in children) SizedBox(width: width, child: child),
        ],
      );
    },
  );
}

class _Notice extends StatelessWidget {
  const _Notice(this.message, {this.error = false});

  final String message;
  final bool error;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: _Space.md),
    decoration: BoxDecoration(
      color: error ? _Brand.dangerSoft : _Brand.mist,
      borderRadius: BorderRadius.circular(_Corner.control),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(
            error ? Icons.error_outline_rounded : Icons.info_outline_rounded,
            size: 19,
            color: error ? _Brand.danger : _Brand.blue,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: Theme.of(context).textTheme.bodySmall!.copyWith(
              color: error ? _Brand.danger : _Brand.navy,
            ),
          ),
        ),
      ],
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => _Panel(
    padding: const EdgeInsets.symmetric(
      horizontal: _Space.xl,
      vertical: _Space.xxxl,
    ),
    children: [
      const Center(child: _Drop(width: 24, color: _Brand.sky)),
      Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

/// A large round symbol that heads a waiting or finished screen.
class _Emblem extends StatelessWidget {
  const _Emblem(this.icon, {this.tone = _Tone.info});

  final IconData icon;
  final _Tone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = _toneColors(tone);
    return Center(
      child: CircleAvatar(
        radius: 46,
        backgroundColor: background,
        child: Icon(icon, size: 46, color: foreground),
      ),
    );
  }
}

/// Keeps sign-in and result screens readable on wide windows.
Widget _narrow(Widget child) => Center(
  child: ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 440),
    child: child,
  ),
);

/// Previous and next stay at the edges, wherever either of them is missing.
Widget _pager({Widget? previous, required String label, Widget? next}) =>
    Builder(
      builder: (context) {
        final caption = Padding(
          padding: const EdgeInsets.symmetric(horizontal: _Space.sm),
          child: Text(label, style: Theme.of(context).textTheme.labelMedium),
        );
        final left = Expanded(
          child: Align(alignment: Alignment.centerLeft, child: previous),
        );
        final right = Expanded(
          child: Align(alignment: Alignment.centerRight, child: next),
        );
        return _largeText(context)
            ? Column(
                children: [
                  caption,
                  Row(children: [left, right]),
                ],
              )
            : Row(children: [left, caption, right]);
      },
    );

/// A small reload control that does not compete with the page's main action.
Widget _reloadButton(VoidCallback? onPressed, [String label = '새로고침']) => Align(
  alignment: Alignment.centerRight,
  child: OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: _Space.sm),
    ),
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.refresh_rounded, size: 18),
        const SizedBox(width: 6),
        Text(label),
      ],
    ),
  ),
);

/// Two actions of one decision, side by side with the preferred one on the right.
Widget _decision({
  required Widget secondary,
  required Widget primary,
  int primaryFlex = 2,
}) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Expanded(child: secondary),
    const SizedBox(width: _Space.md),
    Expanded(flex: primaryFlex, child: primary),
  ],
);
