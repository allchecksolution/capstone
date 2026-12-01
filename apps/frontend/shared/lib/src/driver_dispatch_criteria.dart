part of '../allcheck_ui.dart';

class _DriverDispatchCriteriaForm extends StatefulWidget {
  const _DriverDispatchCriteriaForm({
    required this.version,
    required this.specialties,
    required this.activityRegions,
    required this.busy,
    required this.onSave,
  });

  final int version;
  final List<String> specialties;
  final List<String> activityRegions;
  final bool busy;
  final Future<void> Function(int, List<String>, List<String>) onSave;

  @override
  State<_DriverDispatchCriteriaForm> createState() =>
      _DriverDispatchCriteriaFormState();
}

class _DriverDispatchCriteriaFormState
    extends State<_DriverDispatchCriteriaForm> {
  final _regionInput = TextEditingController();
  late int _version;
  late Set<String> _specialties;
  late Set<String> _regions;
  late List<String> _regionOptions;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  void _loadCurrent() {
    _version = widget.version;
    _specialties = widget.specialties.toSet();
    _regions = widget.activityRegions.toSet();
    _regionOptions = {...DriverScreens.regions, ..._regions}.toList();
    _regionInput.clear();
    _validationError = null;
  }

  @override
  void dispose() {
    _regionInput.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final extraRegion = _regionInput.text.trim();
    final regions = {..._regions, if (extraRegion.isNotEmpty) extraRegion};
    final error = switch ((_specialties.length, regions.length)) {
      (< 1 || > 3, _) => '전문 분야는 1~3개를 선택해 주세요.',
      (_, < 1 || > 20) => '활동 지역은 1~20개를 입력해 주세요.',
      _ when extraRegion.length > 100 => '기타 활동 지역은 100자 이내로 입력해 주세요.',
      _ => null,
    };
    setState(() => _validationError = error);
    if (error != null) return;
    await widget.onSave(_version, _specialties.toList(), regions.toList());
  }

  @override
  Widget build(BuildContext context) {
    final stale = widget.version != _version;
    final enabled = !widget.busy && !stale;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('전문 분야', style: theme.textTheme.titleMedium),
        _choices(DriverScreens.specialties, _specialties, enabled),
        const SizedBox(height: 16),
        Text('활동 지역', style: theme.textTheme.titleMedium),
        _choices(_regionOptions, _regions, enabled),
        const SizedBox(height: 12),
        TextField(
          controller: _regionInput,
          enabled: enabled,
          decoration: const InputDecoration(labelText: '기타 활동 지역'),
        ),
        if (_validationError case final error?)
          Text(error, style: TextStyle(color: theme.colorScheme.error)),
        const SizedBox(height: 12),
        if (stale) ...[
          const Text('다른 곳에서 기사 정보가 변경되었습니다. 최신 값을 불러와 주세요.'),
          OutlinedButton(
            onPressed: widget.busy ? null : () => setState(_loadCurrent),
            child: const Text('최신 정보 불러오기'),
          ),
        ],
        FilledButton(
          onPressed: enabled ? _save : null,
          child: const Text('저장'),
        ),
      ],
    );
  }

  Widget _choices(List<String> options, Set<String> selected, bool enabled) =>
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final option in options)
            FilterChip(
              label: Text(option),
              selected: selected.contains(option),
              onSelected: enabled
                  ? (value) => setState(() {
                      if (value) {
                        selected.add(option);
                      } else {
                        selected.remove(option);
                      }
                    })
                  : null,
            ),
        ],
      );
}
