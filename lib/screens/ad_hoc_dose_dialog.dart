part of '../main.dart';

const _adHocUnitSuggestions = <String>[
  'comprimido(s)',
  'cápsula(s)',
  'gota(s)',
  'mL',
  'mg',
  'g',
  'unidade(s)',
];

double? parseAdHocDoseValue(String raw) {
  final normalized = raw.trim().replaceAll(',', '.');
  if (normalized.isEmpty) return null;
  final parsed = double.tryParse(normalized);
  if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
  return parsed;
}

Future<bool> openAdHocDoseDialog(
  BuildContext context, {
  DoseRecord? record,
  DateTime? initialDate,
  Future<bool> Function(
          {required String medicationName,
          required double doseValue,
          required String doseUnit,
          required DateTime takenAt,
          int? linkedMedicationId,
          String? reason,
          String? note,
          bool deductStock,
          String? adHocId})?
      onCreate,
  Future<bool> Function(
          {required DoseRecord original,
          required String medicationName,
          required double doseValue,
          required String doseUnit,
          required DateTime takenAt,
          int? linkedMedicationId,
          String? reason,
          String? note,
          bool deductStock})?
      onUpdate,
}) async {
  final saved = await showMiauDialog<bool>(
    context: context,
    builder: (_) => AdHocDoseDialog(
      record: record,
      initialDate: initialDate,
      onCreate: onCreate,
      onUpdate: onUpdate,
    ),
  );
  return saved == true;
}

class AdHocDoseDialog extends StatefulWidget {
  const AdHocDoseDialog({
    super.key,
    this.record,
    this.initialDate,
    this.onCreate,
    this.onUpdate,
  });

  final DoseRecord? record;
  final DateTime? initialDate;
  final Future<bool> Function({
    required String medicationName,
    required double doseValue,
    required String doseUnit,
    required DateTime takenAt,
    int? linkedMedicationId,
    String? reason,
    String? note,
    bool deductStock,
    String? adHocId,
  })? onCreate;
  final Future<bool> Function({
    required DoseRecord original,
    required String medicationName,
    required double doseValue,
    required String doseUnit,
    required DateTime takenAt,
    int? linkedMedicationId,
    String? reason,
    String? note,
    bool deductStock,
  })? onUpdate;

  @override
  State<AdHocDoseDialog> createState() => _AdHocDoseDialogState();
}

class _AdHocDoseDialogState extends State<AdHocDoseDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _doseController;
  late final TextEditingController _unitController;
  late final TextEditingController _reasonController;
  late final TextEditingController _noteController;
  late final String _submissionId;

  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  int? _linkedMedicationId;
  bool _deductStock = false;
  bool _saving = false;
  bool _showSuggestions = false;

  String? _nameError;
  String? _doseError;
  String? _unitError;
  String? _dateTimeError;
  String? _saveError;

  bool get _isEditing => widget.record != null;

  Medication? get _linkedMedication => _linkedMedicationId == null
      ? null
      : store.items.where((item) => item.id == _linkedMedicationId).firstOrNull;

  @override
  void initState() {
    super.initState();
    final record = widget.record;
    final now = DateTime.now();
    _submissionId = record?.adHocId ?? store.generateAdHocId(now);

    if (record != null) {
      final parsedDate = DateTime.tryParse(record.dateKey);
      final taken = record.takenAt ?? parsedDate ?? now;
      _selectedDate = DateTime(taken.year, taken.month, taken.day);
      _selectedTime = TimeOfDay.fromDateTime(taken);
      _nameController = TextEditingController(text: record.medicationName);
      final extracted = _splitDoseAndUnit(record);
      _doseController = TextEditingController(text: extracted.dose);
      _unitController = TextEditingController(text: extracted.unit);
      _reasonController = TextEditingController(text: record.reason ?? '');
      _noteController = TextEditingController(text: record.note ?? '');
      if (record.medicationId != MedicationStore.adHocUnlinkedMedicationId &&
          store.items.any((item) => item.id == record.medicationId)) {
        _linkedMedicationId = record.medicationId;
        _deductStock = record.stockConsumed > 0;
      }
    } else {
      final initial = widget.initialDate ?? now;
      _selectedDate = DateTime(initial.year, initial.month, initial.day);
      _selectedTime = TimeOfDay.fromDateTime(now);
      _nameController = TextEditingController();
      _doseController = TextEditingController(text: '1');
      _unitController = TextEditingController(text: 'comprimido(s)');
      _reasonController = TextEditingController();
      _noteController = TextEditingController();
    }
  }

  ({String dose, String unit}) _splitDoseAndUnit(DoseRecord record) {
    if (record.doseValue != null &&
        record.doseUnit != null &&
        record.doseUnit!.trim().isNotEmpty) {
      return (
        dose: formatQuantity(record.doseValue!),
        unit: record.doseUnit!.trim(),
      );
    }
    final parts = record.amount.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2 && parseAdHocDoseValue(parts.first) != null) {
      return (dose: parts.first, unit: parts.sublist(1).join(' '));
    }
    return (dose: record.amount.trim(), unit: 'unidade(s)');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _doseController.dispose();
    _unitController.dispose();
    _reasonController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _onNameChanged(String value) {
    final linked = _linkedMedication;
    if (linked != null &&
        value.trim().toLowerCase() != linked.name.trim().toLowerCase()) {
      _linkedMedicationId = null;
      _deductStock = false;
    }
    setState(() {
      _nameError = null;
      _saveError = null;
      _showSuggestions = store.items.isNotEmpty;
    });
  }

  void _selectMedication(Medication medication) {
    setState(() {
      _linkedMedicationId = medication.id;
      _nameController.text = medication.name;
      _nameController.selection =
          TextSelection.collapsed(offset: medication.name.length);
      _doseController.text = formatQuantity(medication.unitsPerDose);
      _unitController.text = medication.stockUnit.trim().isNotEmpty
          ? medication.stockUnit.trim()
          : medication.form.unit;
      _deductStock = false;
      _showSuggestions = false;
      _nameError = null;
      _doseError = null;
      _unitError = null;
      _saveError = null;
    });
  }

  void _unlinkMedication() {
    setState(() {
      _linkedMedicationId = null;
      _deductStock = false;
      _saveError = null;
    });
  }

  List<Medication> _matchingMedications() {
    if (store.items.isEmpty) return const [];
    final query = _nameController.text.trim().toLowerCase();
    if (query.isEmpty) {
      return store.items.take(5).toList();
    }
    return store.items
        .where((item) => item.name.toLowerCase().contains(query))
        .take(5)
        .toList();
  }

  double? _availableStock(Medication med) {
    final current = med.stockRemaining;
    if (current == null) return null;
    final original = widget.record;
    if (original != null &&
        original.medicationId == med.id &&
        original.stockConsumed > 0) {
      return current + original.stockConsumed;
    }
    return current;
  }

  Future<void> _pickDate() async {
    if (_saving) return;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initial = _selectedDate.isAfter(today) ? today : _selectedDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 3),
      lastDate: today,
      locale: const Locale('pt', 'BR'),
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDate = DateTime(picked.year, picked.month, picked.day);
        _dateTimeError = null;
        _saveError = null;
      });
    }
  }

  Future<void> _pickTime() async {
    if (_saving) return;
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
      helpText: 'Horário da dose',
      confirmText: 'Confirmar',
      cancelText: 'Cancelar',
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedTime = picked;
        _dateTimeError = null;
        _saveError = null;
      });
    }
  }

  Future<void> _submit() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    final doseValue = parseAdHocDoseValue(_doseController.text);
    final unit = _unitController.text.trim();
    final takenAt = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _selectedTime.hour,
      _selectedTime.minute,
    );
    final now = DateTime.now();

    final nameErr = name.isEmpty ? 'Informe o nome do medicamento.' : null;
    final doseErr =
        doseValue == null ? 'Informe uma dose maior que zero.' : null;
    final unitErr = unit.isEmpty ? 'Informe a unidade.' : null;
    final dateErr = takenAt.isAfter(now)
        ? 'A data e o horário não podem estar no futuro.'
        : null;

    if (nameErr != null ||
        doseErr != null ||
        unitErr != null ||
        dateErr != null ||
        doseValue == null) {
      setState(() {
        _nameError = nameErr;
        _doseError = doseErr;
        _unitError = unitErr;
        _dateTimeError = dateErr;
        _saveError = null;
      });
      return;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });

    final linked = _linkedMedication;
    final shouldDeduct = _deductStock;
    if (shouldDeduct &&
        (linked == null ||
            !store._adHocStockUnitMatches(linked, unit) ||
            (_availableStock(linked) ?? 0) < doseValue)) {
      setState(() {
        _saving = false;
        _saveError =
            'Confira a unidade e a quantidade do estoque ou desmarque o abatimento.';
      });
      return;
    }

    try {
      final bool saved;
      if (_isEditing) {
        final updater = widget.onUpdate ?? store.updateAdHocDose;
        saved = await updater(
          original: widget.record!,
          medicationName: name,
          doseValue: doseValue,
          doseUnit: unit,
          takenAt: takenAt,
          linkedMedicationId: linked?.id,
          reason: _reasonController.text,
          note: _noteController.text,
          deductStock: shouldDeduct,
        );
      } else {
        final creator = widget.onCreate ?? store.recordAdHocDose;
        saved = await creator(
          medicationName: name,
          doseValue: doseValue,
          doseUnit: unit,
          takenAt: takenAt,
          linkedMedicationId: linked?.id,
          reason: _reasonController.text,
          note: _noteController.text,
          deductStock: shouldDeduct,
          adHocId: _submissionId,
        );
      }
      if (!saved) throw StateError('Registro não confirmado.');
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError =
            'Não foi possível salvar agora. Seus dados continuam preenchidos; tente novamente.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final linked = _linkedMedication;
    final availableStock = linked == null ? null : _availableStock(linked);
    final matches = _matchingMedications();
    final isLargeText = MediaQuery.textScalerOf(context).scale(1) >= 1.4;

    final doseField = TextField(
      key: const ValueKey('adhoc-dose'),
      controller: _doseController,
      enabled: !_saving,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: 'Dose tomada',
        hintText: 'Ex.: 0,5 ou 1',
        errorText: _doseError,
      ),
      onChanged: (_) => setState(() {
        _doseError = null;
        _saveError = null;
      }),
    );

    final unitField = TextField(
      key: const ValueKey('adhoc-unit'),
      controller: _unitController,
      enabled: !_saving,
      decoration: InputDecoration(
        labelText: 'Unidade',
        hintText: 'Ex.: comprimido, gotas, mL',
        errorText: _unitError,
      ),
      onChanged: (_) => setState(() {
        _unitError = null;
        _saveError = null;
      }),
    );

    return AlertDialog(
      backgroundColor: blush,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      title: Text(
        _isEditing ? 'Corrigir dose avulsa' : 'Registrar dose avulsa',
        style: TextStyle(color: ink, fontWeight: FontWeight.w800),
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Salva apenas no histórico como Avulsa, sem criar tratamento ou alarmes.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('adhoc-name'),
                controller: _nameController,
                enabled: !_saving,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Medicamento',
                  hintText: 'Nome livre ou cadastrado',
                  errorText: _nameError,
                  suffixIcon: store.items.isEmpty
                      ? null
                      : IconButton(
                          tooltip: _showSuggestions
                              ? 'Ocultar cadastrados'
                              : 'Usar cadastrado',
                          icon: Icon(
                            _showSuggestions ? Icons.expand_less : Icons.search,
                            color: pink,
                          ),
                          onPressed: _saving
                              ? null
                              : () => setState(
                                    () => _showSuggestions = !_showSuggestions,
                                  ),
                        ),
                ),
                onTap: () {
                  if (store.items.isNotEmpty && !_showSuggestions) {
                    setState(() => _showSuggestions = true);
                  }
                },
                onChanged: _onNameChanged,
              ),
              if (linked != null) ...[
                const SizedBox(height: 6),
                InputChip(
                  avatar: Icon(Icons.link, size: 16, color: deepPink),
                  label: Text('Cadastrado: ${linked.name}'),
                  onDeleted: _saving ? null : _unlinkMedication,
                  deleteButtonTooltipMessage: 'Usar nome livre',
                ),
              ],
              if (_showSuggestions && matches.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  'Reutilizar cadastrado:',
                  style: TextStyle(color: muted, fontSize: 11),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final med in matches)
                      ActionChip(
                        key: ValueKey('adhoc-suggest-${med.id}'),
                        label: Text(med.name),
                        onPressed:
                            _saving ? null : () => _selectMedication(med),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  if (isLargeText || constraints.maxWidth < 260) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        doseField,
                        const SizedBox(height: 10),
                        unitField,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 2, child: doseField),
                      const SizedBox(width: 10),
                      Expanded(flex: 3, child: unitField),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final unit in _adHocUnitSuggestions)
                    ActionChip(
                      label: Text(unit, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                      onPressed: _saving
                          ? null
                          : () => setState(() {
                                _unitController.text = unit;
                                _unitError = null;
                                _saveError = null;
                              }),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ListTile(
                key: const ValueKey('adhoc-date'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(Icons.calendar_today_outlined, color: pink),
                title: const Text('Data'),
                subtitle: Text(
                  DateFormat('dd/MM/yyyy').format(_selectedDate),
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                ),
                onTap: _pickDate,
              ),
              ListTile(
                key: const ValueKey('adhoc-time'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(Icons.access_time, color: pink),
                title: const Text('Horário'),
                subtitle: Text(
                  formatTimeOfDay(_selectedTime),
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700),
                ),
                onTap: _pickTime,
              ),
              if (_dateTimeError != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _dateTimeError!,
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
              if (linked != null && availableStock != null) ...[
                const SizedBox(height: 4),
                CheckboxListTile(
                  key: const ValueKey('adhoc-deduct-stock'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: availableStock > 0 && _deductStock,
                  onChanged: _saving || availableStock <= 0
                      ? null
                      : (checked) => setState(() {
                            _deductStock = checked == true;
                            _saveError = null;
                          }),
                  title: Text(
                    availableStock <= 0
                        ? 'Estoque zerado (${linked.stockUnit})'
                        : 'Abater do estoque (${linked.stockUnit})',
                    style: TextStyle(color: ink, fontSize: 13),
                  ),
                  subtitle: Text(
                    'Disponível: ${formatQuantity(availableStock)} ${linked.stockUnit}',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('adhoc-reason'),
                controller: _reasonController,
                enabled: !_saving,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Motivo ou sintoma (opcional)',
                  hintText: 'Ex.: dor de cabeça, enxaqueca, enjoo',
                ),
                onChanged: (_) => setState(() => _saveError = null),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('adhoc-note'),
                controller: _noteController,
                enabled: !_saving,
                textCapitalization: TextCapitalization.sentences,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Observação (opcional)',
                  hintText: 'Detalhes extras se quiser',
                ),
                onChanged: (_) => setState(() => _saveError = null),
              ),
              if (_saveError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _saveError!,
                  key: const ValueKey('adhoc-save-error'),
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          key: const ValueKey('adhoc-save'),
          style: FilledButton.styleFrom(backgroundColor: pink),
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : Text(_isEditing ? 'Salvar alterações' : 'Salvar registro'),
        ),
      ],
    );
  }
}
