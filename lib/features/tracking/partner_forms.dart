import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/icons/app_icon.dart';
import '../../core/masters.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../../core/widgets/file_pick.dart';
import '../../core/widgets/form.dart';
import '../../core/widgets/form_draft.dart';
import '../../core/widgets/lists_pending.dart';
import '../../core/widgets/page.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/submit.dart';
import '../../core/widgets/widgets.dart';
import '../field/gps.dart';
import '../onboarding/onboarding.dart';
import '../onboarding/step_details.dart';
import 'partner.dart';
import 'track_session.dart';

final _panRe = RegExp(r'^[A-Z]{5}[0-9]{4}[A-Z]$');

String? _t(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

/// The form for the partner's current step.
Widget partnerFormFor(PartnerMe me, StepKey key) => switch (key) {
  StepKey.storeBasics => PartnerStoreScreen(me: me),
  StepKey.ownerDocuments => PartnerDocsScreen(me: me),
  StepKey.payment => const PartnerPaymentScreen(),
  StepKey.drugLicence => PartnerDrugLicenceScreen(me: me),
  StepKey.partnerVerification => const SizedBox.shrink(),
};

/// Customer-side submit: same flow, partner token.
mixin _PartnerSubmit<T extends ConsumerStatefulWidget> on FormSubmit<T> {
  @override
  ApiClient get submitApi => ref.read(trackApiProvider);
}

/// Drafts of the customer's forms, kept under the customer.
mixin _PartnerDraft<T extends ConsumerStatefulWidget> on FormDraft<T> {
  @override
  String? get draftAccount => ref.read(customerAccountProvider);
}

class _FixCard extends StatelessWidget {
  const _FixCard(this.me);

  final PartnerMe me;

  @override
  Widget build(BuildContext context) {
    if (me.rejectionReason == null) return const SizedBox.shrink();
    final c = context.colors;
    return AppCard(
      color: c.tintOf(c.danger),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Please correct this', style: context.text.bodyStrong.copyWith(color: c.danger)),
          Text(me.rejectionReason!, style: context.text.body),
        ],
      ),
    );
  }
}

class PartnerStoreScreen extends ConsumerStatefulWidget {
  const PartnerStoreScreen({super.key, required this.me});

  final PartnerMe me;

  @override
  ConsumerState<PartnerStoreScreen> createState() => _PartnerStoreState();
}

class _PartnerStoreState extends ConsumerState<PartnerStoreScreen>
    with FormSubmit, _PartnerSubmit, FormDraft, _PartnerDraft {
  StoreDetails get _s => widget.me.store;
  late final _name = TextEditingController(text: _s.name ?? '');
  late final _pan = TextEditingController(text: _s.pan ?? '');
  late final _gst = TextEditingController(text: _s.gstin ?? '');
  late final _area = TextEditingController(text: _s.areaSqft?.toString() ?? '');
  late final _address = TextEditingController(text: _s.address ?? '');
  late final _pincode = TextEditingController(text: _s.pincode ?? '');
  late final _city = TextEditingController(text: _s.city ?? '');
  late final _state = TextEditingController(text: _s.state ?? '');
  late String? _format = _s.format?.toLowerCase();
  late double? _lat = _s.latitude;
  late double? _lng = _s.longitude;

  /// Whether the pin came from a mock location. Null for a pin the CRM already has.
  bool? _mock;
  PickedFile? _photo;
  bool _locating = false;
  final _err = <String, String>{};

  @override
  String get draftKey => 'store';

  @override
  Map<String, TextEditingController> get draftText => {
    'name': _name,
    'area': _area,
    'address': _address,
    'pincode': _pincode,
    'city': _city,
    'state': _state,
  };

  @override
  Map<String, Object?> draftChoices() => {'format': _format, 'lat': _lat, 'lng': _lng, 'mock': _mock};

  @override
  void restoreChoices(Map<String, dynamic> saved) {
    _format = saved['format'] as String?;
    _lat = (saved['lat'] as num?)?.toDouble();
    _lng = (saved['lng'] as num?)?.toDouble();
    _mock = saved['mock'] as bool?;
  }

  @override
  String get draftLeavesOut => 'PAN, GSTIN and photos';

  bool _flagged(String f) => widget.me.rejectedFields.contains(f);
  String? _e(String f) =>
      _err[f] ??
      fieldError(f) ??
      (_flagged(f) && !(f == 'storefront' && _photo != null) ? 'Please correct this.' : null);

  @override
  void dispose() {
    for (final c in [_name, _pan, _gst, _area, _address, _pincode, _city, _state]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    Position? p;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm != LocationPermission.denied && perm != LocationPermission.deniedForever) {
        p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 15)),
        );
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (p != null && !p.isMocked) {
        _lat = p.latitude;
        _lng = p.longitude;
        _mock = false;
      }
    });
    if (p == null) showSaveError(context, "Couldn't get your location. Check that location is on.");
    if (p?.isMocked ?? false) showSaveError(context, mockPinMessage);
  }

  void _save() {
    _err.clear();
    if (_t(_name) == null) _err['store_name'] = 'Enter the store name.';
    if (!_panRe.hasMatch(_pan.text.trim().toUpperCase())) _err['store_pan'] = 'PAN looks like ABCDE1234F.';
    if (_t(_address) == null) _err['address'] = 'Enter the shop address.';
    if (!RegExp(r'^\d{6}$').hasMatch(_pincode.text.trim())) _err['pincode'] = 'Pincode is 6 digits.';
    if (_lat == null) _err['latitude'] = 'Pin the shop location.';
    if (_flagged('storefront') && _photo == null) _err['storefront'] = 'Add a clear photo of the shop front.';
    setState(() {});
    if (_err.isNotEmpty) return;
    submit(
      (api) => api.multipart<dynamic>(
        '/partner/store-basics',
        fields: {
          'store_name': _t(_name),
          'store_format': _format,
          'store_pan': _pan.text.trim().toUpperCase(),
          'gstin': _t(_gst)?.toUpperCase(),
          'carpet_area_sqft': int.tryParse(_area.text.trim()),
          'latitude': _lat,
          'longitude': _lng,
          'is_mock_location': _mock == null ? null : (_mock! ? 1 : 0), // a form field: the CRM reads 1 or 0
          'address': _t(_address),
          'pincode': _pincode.text.trim(),
          'city': _t(_city),
          'state': _t(_state),
        },
        files: {if (_photo != null) 'storefront': _photo!.path},
      ),
      done: 'Store details sent',
    );
  }

  @override
  Widget build(BuildContext context) {
    final masters = ref.watch(partnerMastersProvider);
    return FormPage(
      title: 'Store details',
      submitLabel: 'Send',
      submitting: submitting,
      onSubmit: masters.hasValue ? _save : null,
      children: [
        ...draftOffer(),
        _FixCard(widget.me),
        AppField(
          controller: _name,
          label: 'Store name',
          textCapitalization: TextCapitalization.words,
          errorText: _e('store_name'),
        ),
        if (masters.value case final m?)
          ChoiceGroup<String>(
            label: 'Format',
            options: [for (final f in m.storeFormats) (f.value, f.label)],
            value: _format,
            onChanged: (v) => setState(() => _format = v),
            errorText: _e('store_format'),
          )
        else
          ListsPending(masters, onRetry: () => ref.invalidate(partnerMastersProvider)),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppField(
                controller: _pan,
                label: 'Store PAN',
                maxLength: 10,
                textCapitalization: TextCapitalization.characters,
                errorText: _e('store_pan'),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppField(
                controller: _gst,
                label: 'GSTIN',
                hint: 'Optional',
                maxLength: 15,
                textCapitalization: TextCapitalization.characters,
                errorText: _e('gstin'),
              ),
            ),
          ],
        ),
        AppField(
          controller: _area,
          label: 'Carpet area, sq ft',
          keyboardType: TextInputType.number,
          errorText: _e('carpet_area_sqft'),
        ),
        AppField(
          controller: _address,
          label: 'Shop address',
          minLines: 2,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          errorText: _e('address'),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppField(
                controller: _pincode,
                label: 'Pincode',
                keyboardType: TextInputType.number,
                maxLength: 6,
                errorText: _e('pincode'),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppField(controller: _city, label: 'City', errorText: _e('city')),
            ),
          ],
        ),
        AppField(controller: _state, label: 'State', errorText: _e('state')),
        PickerField(
          label: 'Shop location',
          value: _lat == null ? null : 'Pinned · ${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}',
          hint: _locating ? 'Finding your location…' : 'Pin where I am now',
          icon: AppIcons.locate,
          errorText: _e('latitude'),
          onTap: _locating ? () {} : _locate,
        ),
        FileSlot(
          label: 'Shop front photo',
          hint: 'Signboard visible',
          file: _photo,
          allowPdf: false,
          existingLabel: _s.name == null ? null : 'On file · add a new one to replace',
          onPick: (f) => setState(() => _photo = f),
          errorText: _e('storefront'),
        ),
      ],
    );
  }
}

class PartnerDocsScreen extends ConsumerStatefulWidget {
  const PartnerDocsScreen({super.key, required this.me});

  final PartnerMe me;

  @override
  ConsumerState<PartnerDocsScreen> createState() => _PartnerDocsState();
}

class _PartnerDocsState extends ConsumerState<PartnerDocsScreen>
    with FormSubmit, _PartnerSubmit, FormDraft, _PartnerDraft {
  OwnerDetails get _o => widget.me.owner;
  late final _name = TextEditingController(text: _o.name ?? widget.me.name ?? '');
  late final _mobile = TextEditingController(text: _o.mobile ?? widget.me.mobile ?? '');
  late final _email = TextEditingController(text: _o.email ?? '');
  late final _address = TextEditingController(text: _o.address ?? '');
  late final _pan = TextEditingController(text: _o.pan ?? '');
  final _aadhaar = TextEditingController();
  late final _pharmacist = TextEditingController(text: _o.pharmacistName ?? '');
  late final _pharmacistReg = TextEditingController(text: _o.pharmacistRegNo ?? '');
  final _docs = <String, _DocDraft>{};
  final _err = <String, String>{};

  @override
  String get draftKey => 'owner';

  @override
  Map<String, TextEditingController> get draftText => {
    'name': _name,
    'mobile': _mobile,
    'email': _email,
    'address': _address,
    'pharmacist': _pharmacist,
  };

  @override
  String get draftLeavesOut => 'PAN, Aadhaar, registration numbers and documents';

  _DocDraft _doc(String type) => _docs.putIfAbsent(type, _DocDraft.new);
  OnboardingDoc? _existing(String type) => widget.me.documents.where((d) => d.type == type).lastOrNull;
  bool _has(String type) => _doc(type).file != null || !(_existing(type)?.rejected ?? true);

  @override
  void dispose() {
    for (final c in [
      _name,
      _mobile,
      _email,
      _address,
      _pan,
      _aadhaar,
      _pharmacist,
      _pharmacistReg,
      for (final d in _docs.values) d.number,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save(List<DocType> types) {
    _err.clear();
    if (_t(_name) == null) _err['owner_name'] = 'Enter your name.';
    if (!_panRe.hasMatch(_pan.text.trim().toUpperCase())) _err['owner_pan'] = 'PAN looks like ABCDE1234F.';
    final aadhaar = _aadhaar.text.replaceAll(' ', '');
    if (aadhaar.isNotEmpty && !RegExp(r'^\d{12}$').hasMatch(aadhaar)) _err['aadhaar'] = 'Aadhaar is 12 digits.';
    for (final t in types) {
      final d = _doc(t.type);
      if (t.required && !_has(t.type)) _err[t.field] = 'Add this.';
      if (t.alternative case final alt? when !_has(t.type) && !_has(alt)) {
        _err[t.field] = 'Add this, or the ${_label(types, alt)} below.';
      }
      if (d.file == null) continue;
      if (t.needsNumber && _t(d.number) == null) _err['${t.type}_number'] = 'Enter the number.';
      if (t.needsExpiry && d.expiry == null) _err['${t.type}_expiry_date'] = 'Pick the expiry date.';
    }
    setState(() {});
    if (_err.isNotEmpty) return;
    final sending = [
      for (final t in types)
        if (_doc(t.type).file != null) (t, _doc(t.type)),
    ];
    submit(
      (api) => api.multipart<dynamic>(
        '/partner/owner-documents',
        fields: {
          'owner_name': _t(_name),
          'owner_mobile': _t(_mobile),
          'owner_email': _t(_email),
          'owner_address': _t(_address),
          'owner_pan': _pan.text.trim().toUpperCase(),
          if (aadhaar.isNotEmpty) 'aadhaar': aadhaar,
          'pharmacist_name': _t(_pharmacist),
          'pharmacist_reg_no': _t(_pharmacistReg),
          for (final (t, d) in sending) ...{
            if (t.needsNumber) '${t.type}_number': _t(d.number),
            if (t.needsExpiry) '${t.type}_expiry_date': isoDay(d.expiry!),
          },
        },
        files: {for (final (t, d) in sending) t.field: d.file!.path},
      ),
      done: 'Documents sent',
    );
  }

  static String _label(List<DocType> types, String type) =>
      types.where((t) => t.type == type).firstOrNull?.label ?? 'alternative';

  List<Widget> _docFields(DocType t, List<DocType> types) {
    final d = _doc(t.type);
    final sent = _existing(t.type);
    final optional = !t.required && t.alternative == null && t.alternativeFor == null;
    return [
      FileSlot(
        label: [
          t.label,
          if (optional) '(optional)',
          if (t.alternativeFor case final other?) '(instead of the ${_label(types, other)})',
        ].join(' '),
        file: d.file,
        locked: sent?.approved ?? false,
        existingLabel: sent == null || sent.rejected ? null : 'On file · add a new one to replace',
        allowPdf: t.type != 'owner_photo',
        onPick: (f) => setState(() => d.file = f),
        errorText:
            _err[t.field] ??
            fieldError(t.field) ??
            ((sent?.rejected ?? false) && d.file == null
                ? [?sent?.remarks, 'Add a new copy.'].join('. ').replaceAll('..', '.')
                : null),
      ),
      if (d.file != null && t.needsNumber)
        AppField(
          controller: d.number,
          label: '${t.label}: number',
          textCapitalization: TextCapitalization.characters,
          errorText: _err['${t.type}_number'] ?? fieldError('${t.type}_number'),
        ),
      if (d.file != null && t.needsExpiry)
        PickerField(
          label: '${t.label}: valid till',
          value: d.expiry == null ? null : formatDay(d.expiry!),
          hint: 'Pick date',
          icon: AppIcons.calendar,
          errorText: _err['${t.type}_expiry_date'] ?? fieldError('${t.type}_expiry_date'),
          onTap: () async {
            final tomorrow = DateTime.now().add(const Duration(days: 1));
            final v = await pickDate(
              context,
              initial: d.expiry ?? tomorrow.add(const Duration(days: 365)),
              first: tomorrow,
            );
            if (v != null) setState(() => d.expiry = v);
          },
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final masters = ref.watch(partnerMastersProvider);
    final types = masters.value?.documentTypes ?? const <DocType>[];
    return FormPage(
      title: 'Owner documents',
      submitLabel: 'Send',
      submitting: submitting,
      onSubmit: masters.hasValue ? () => _save(types) : null,
      children: [
        ...draftOffer(),
        _FixCard(widget.me),
        const SectionLabel('About you'),
        AppField(
          controller: _name,
          label: 'Full name',
          textCapitalization: TextCapitalization.words,
          errorText: _err['owner_name'] ?? fieldError('owner_name'),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppField(
                controller: _mobile,
                label: 'Mobile',
                keyboardType: TextInputType.phone,
                maxLength: 10,
                errorText: fieldError('owner_mobile'),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppField(
                controller: _pan,
                label: 'PAN',
                maxLength: 10,
                textCapitalization: TextCapitalization.characters,
                errorText: _err['owner_pan'] ?? fieldError('owner_pan'),
              ),
            ),
          ],
        ),
        AppField(
          controller: _aadhaar,
          label: 'Aadhaar',
          hint: _o.aadhaarMasked ?? '12 digits',
          keyboardType: TextInputType.number,
          maxLength: 14,
          errorText: _err['aadhaar'] ?? fieldError('aadhaar'),
        ),
        AppField(
          controller: _email,
          label: 'Email',
          hint: 'Optional',
          keyboardType: TextInputType.emailAddress,
          errorText: fieldError('owner_email'),
        ),
        AppField(
          controller: _address,
          label: 'Home address',
          minLines: 2,
          maxLines: 4,
          errorText: fieldError('owner_address'),
        ),
        const SectionLabel('Pharmacist'),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppField(controller: _pharmacist, label: 'Name', errorText: fieldError('pharmacist_name')),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppField(
                controller: _pharmacistReg,
                label: 'Registration no.',
                errorText: fieldError('pharmacist_reg_no'),
              ),
            ),
          ],
        ),
        const SectionLabel('Documents'),
        if (masters.hasValue)
          for (final t in types) ..._docFields(t, types)
        else
          ListsPending(masters, onRetry: () => ref.invalidate(partnerMastersProvider)),
      ],
    );
  }
}

/// What the customer picked for one document, before it is sent.
class _DocDraft {
  PickedFile? file;
  final number = TextEditingController();
  DateTime? expiry;
}

/// Bank details, what's left to pay, past transfers and a form to report one.
class PartnerPaymentScreen extends ConsumerWidget {
  const PartnerPaymentScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fee = ref.watch(partnerFeeProvider);
    final payments = ref.watch(partnerPaymentsProvider).value ?? const <Payment>[];
    final f = fee.value;
    // Paying needs the real figures from the CRM and an open payment step (documents verified first).
    final canPay = f != null && f.canPay && (f.toReport ?? 0) > 0;
    return PageBody(
      bottom: canPay
          ? ActionBar(
              children: [
                AppButton(
                  label: 'I have paid',
                  icon: AppIcons.rupee,
                  onPressed: () async {
                    final saved = await pushForm<bool>(context, PartnerReportPaymentScreen(fee: f));
                    if (saved == true) ref.read(partnerRevisionProvider.notifier).bump();
                  },
                ),
              ],
            )
          : null,
      children: [
        PageHeader('Franchise fee', onBack: () => Navigator.of(context).maybePop()),
        if (f == null && fee.hasError)
          MessageBlock(
            icon: AppIcons.alert,
            title: "Couldn't load the fee",
            body: 'Check your connection and try again.',
            action: AppButton(
              label: 'Try again',
              kind: ButtonKind.secondary,
              onPressed: () => ref.invalidate(partnerFeeProvider),
            ),
          )
        else if (f == null)
          const SkeletonScope(child: SkeletonCard(lines: 4))
        else if (!f.set)
          AppCard(
            child: Text(
              f.note ?? 'The franchise fee shows here once Dava India sets it.',
              style: context.text.secondary,
            ),
          )
        else ...[
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Left to pay', style: context.text.secondary),
                Text(rupees(f.balance!), style: context.text.title),
                Text(
                  [
                    'Total ${rupees(f.total!)} incl. GST',
                    if (f.paidVerified > 0) '${rupees(f.paidVerified)} received',
                    if (f.paidPending > 0) '${rupees(f.paidPending)} being checked',
                  ].join(' · '),
                  style: context.text.label,
                ),
              ],
            ),
          ),
          if (!f.canPay && f.note != null)
            AppCard(
              color: context.colors.tintOf(context.colors.info),
              child: Text(f.note!, style: context.text.body),
            ),
          if (f.canPay && f.accountNo != null) ...[
            const SectionLabel('Transfer to'),
            GroupedList(
              children: [
                if (f.beneficiary != null) _Copy('Beneficiary', f.beneficiary!),
                _Copy('Account no.', f.accountNo!),
                if (f.ifsc != null) _Copy('IFSC', f.ifsc!),
                if (f.bank != null && f.bank!.isNotEmpty) _Copy('Bank', f.bank!),
              ],
            ),
            Text('Pay by bank transfer or UPI, then tap "I have paid".', style: context.text.label),
          ],
        ],
        if (payments.isNotEmpty) ...[
          const SectionLabel('Your transfers'),
          GroupedList(
            children: [
              for (final p in payments)
                ListRow(
                  title: '${rupees(p.amount)} · ${p.mode ?? ''}',
                  subtitle: [if (p.utr != null) 'UTR ${p.utr}', if (p.date != null) formatDay(p.date!)].join(' · '),
                  trailing: StatusBadge(
                    switch (p.state) {
                      'verified' => 'Received',
                      'rejected' => 'Not found',
                      _ => 'Checking',
                    },
                    tone: switch (p.state) {
                      'verified' => Tone.success,
                      'rejected' => Tone.danger,
                      _ => Tone.info,
                    },
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _Copy extends StatelessWidget {
  const _Copy(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => ListRow(
    title: value,
    subtitle: label,
    trailing: IconTile(
      AppIcons.copy,
      semanticLabel: 'Copy $label',
      onTap: () {
        Clipboard.setData(ClipboardData(text: value));
        showSaved(context, '$label copied');
      },
    ),
  );
}

class PartnerReportPaymentScreen extends ConsumerStatefulWidget {
  const PartnerReportPaymentScreen({super.key, this.fee});

  final Fee? fee;

  @override
  ConsumerState<PartnerReportPaymentScreen> createState() => _PartnerReportPaymentState();
}

class _PartnerReportPaymentState extends ConsumerState<PartnerReportPaymentScreen>
    with FormSubmit, _PartnerSubmit, FormDraft, _PartnerDraft {
  final _utr = TextEditingController();
  late final _amount = TextEditingController(
    text: switch (widget.fee?.toReport) {
      null => '',
      final left => editNumber(left),
    },
  );
  final _payer = TextEditingController();
  final _account = TextEditingController();
  final _bank = TextEditingController();
  DateTime? _date = DateTime.now();

  /// Null until the customer picks: the first of HO's modes then.
  String? _mode;
  PickedFile? _proof;
  final _err = <String, String>{};

  @override
  String get draftKey => 'payment';

  @override
  Map<String, TextEditingController> get draftText => {'utr': _utr, 'amount': _amount, 'payer': _payer, 'bank': _bank};

  @override
  Map<String, Object?> draftChoices() => {'date': _date?.toIso8601String(), 'mode': _mode};

  @override
  void restoreChoices(Map<String, dynamic> saved) {
    _date = draftDate(saved['date']) ?? _date;
    _mode = saved['mode'] as String?;
  }

  @override
  String get draftLeavesOut => 'Account numbers and the payment advice';

  @override
  void dispose() {
    for (final c in [_utr, _amount, _payer, _account, _bank]) {
      c.dispose();
    }
    super.dispose();
  }

  void _save(String? mode) {
    _err.clear();
    if (mode == null) _err['payment_mode'] = 'Pick how you paid.';
    if (!isUtr(cleanUtr(_utr.text))) _err['utr'] = 'The UTR is 10 to 22 letters or digits, from your bank advice.';
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) _err['payment_amount'] = 'Enter the amount you sent.';
    if (_proof == null) _err['proof'] = 'Add the payment advice or a screenshot.';
    setState(() {});
    if (_err.isNotEmpty) return;
    submit(
      (api) => api.multipart<dynamic>(
        '/partner/payment',
        fields: {
          'utr': cleanUtr(_utr.text),
          'payment_date': isoDay(_date!),
          'payment_amount': amount,
          'payment_mode': mode,
          'payer_name': _t(_payer),
          'payer_account': _t(_account),
          'payer_bank': _t(_bank),
        },
        files: {'proof': _proof!.path},
      ),
      done: "Thanks. We'll confirm once the transfer is checked.",
    );
  }

  @override
  Widget build(BuildContext context) {
    final lists = ref.watch(partnerMastersProvider);
    final modes = lists.value?.paymentModes ?? const [];
    final mode = pickedOrFirst(_mode, modes);
    return FormPage(
      title: 'Report a transfer',
      submitLabel: 'Send',
      submitting: submitting,
      onSubmit: modes.isEmpty ? null : () => _save(mode),
      children: [
        ...draftOffer(),
        AppField(
          controller: _utr,
          label: 'UTR / reference',
          hint: 'From your bank or UPI app',
          textCapitalization: TextCapitalization.characters,
          errorText: _err['utr'] ?? fieldError('utr'),
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppField(
                controller: _amount,
                label: 'Amount, ₹',
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                errorText: _err['payment_amount'] ?? fieldError('payment_amount'),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: PickerField(
                label: 'Paid on',
                value: _date == null ? null : formatDay(_date!),
                hint: 'Pick date',
                icon: AppIcons.calendar,
                onTap: () async {
                  final now = DateTime.now();
                  final d = await pickDate(
                    context,
                    initial: _date,
                    first: now.subtract(const Duration(days: 180)),
                    last: now,
                  );
                  if (d != null) setState(() => _date = d);
                },
              ),
            ),
          ],
        ),
        if (modes.isEmpty)
          ListsPending(lists, onRetry: () => ref.invalidate(partnerMastersProvider))
        else
          ChoiceGroup<String>(
            label: 'Mode',
            options: modes,
            value: mode,
            required: true,
            errorText: _err['payment_mode'] ?? fieldError('payment_mode'),
            onChanged: (v) => setState(() => _mode = v),
          ),
        AppField(
          controller: _payer,
          label: 'Paid by',
          hint: 'Account holder name',
          textCapitalization: TextCapitalization.words,
        ),
        AppField(
          controller: _account,
          label: 'Paid from account no.',
          hint: 'Optional · last 4 digits are enough',
          keyboardType: TextInputType.number,
        ),
        AppField(controller: _bank, label: 'Paid from bank', hint: 'Optional'),
        FileSlot(
          label: 'Payment advice or screenshot',
          file: _proof,
          onPick: (f) => setState(() => _proof = f),
          errorText: _err['proof'] ?? fieldError('proof'),
        ),
      ],
    );
  }
}

class PartnerDrugLicenceScreen extends ConsumerStatefulWidget {
  const PartnerDrugLicenceScreen({super.key, required this.me});

  final PartnerMe me;

  @override
  ConsumerState<PartnerDrugLicenceScreen> createState() => _PartnerDrugLicenceState();
}

class _PartnerDrugLicenceState extends ConsumerState<PartnerDrugLicenceScreen>
    with FormSubmit, _PartnerSubmit, FormDraft, _PartnerDraft {
  late final _number = TextEditingController(text: widget.me.drugLicence.number ?? '');
  late String? _form = widget.me.drugLicence.form;
  late DateTime? _validTill = widget.me.drugLicence.validTill;
  PickedFile? _file;
  final _err = <String, String>{};

  @override
  String get draftKey => 'licence';

  @override
  Map<String, TextEditingController> get draftText => const {};

  @override
  Map<String, Object?> draftChoices() => {'form': _form, 'valid_till': _validTill?.toIso8601String()};

  @override
  void restoreChoices(Map<String, dynamic> saved) {
    _form = saved['form'] as String?;
    _validTill = draftDate(saved['valid_till']);
  }

  @override
  String get draftLeavesOut => 'The licence number and photo';

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  void _save(String? form) {
    _err.clear();
    if (_t(_number) == null) _err['dl_number'] = 'Enter the licence number.';
    if (form == null) _err['dl_form'] = 'Pick the form.';
    if (_validTill == null) _err['dl_valid_till'] = 'Pick the expiry date.';
    if (_file == null) _err['file'] = 'Add the licence.';
    setState(() {});
    if (_err.isNotEmpty) return;
    submit(
      (api) => api.multipart<dynamic>(
        '/partner/drug-licence',
        fields: {'dl_number': _t(_number), 'dl_form': form, 'dl_valid_till': isoDay(_validTill!)},
        files: {'file': _file!.path},
      ),
      done: 'Drug licence sent',
    );
  }

  @override
  Widget build(BuildContext context) {
    final lists = ref.watch(partnerMastersProvider);
    final forms = lists.value?.dlForms ?? const [];
    final form = listed(_form, forms);
    return FormPage(
      title: 'Drug licence',
      submitLabel: 'Send',
      submitting: submitting,
      onSubmit: forms.isEmpty ? null : () => _save(form),
      children: [
        ...draftOffer(),
        _FixCard(widget.me),
        AppField(
          controller: _number,
          label: 'Licence number',
          textCapitalization: TextCapitalization.characters,
          errorText: _err['dl_number'] ?? fieldError('dl_number'),
        ),
        if (forms.isEmpty)
          ListsPending(lists, onRetry: () => ref.invalidate(partnerMastersProvider))
        else
          ChoiceGroup<String>(
            label: 'Form',
            options: forms,
            value: form,
            required: true,
            errorText: _err['dl_form'] ?? fieldError('dl_form'),
            onChanged: (v) => setState(() => _form = v),
          ),
        PickerField(
          label: 'Valid till',
          value: _validTill == null ? null : formatDay(_validTill!),
          hint: 'Pick date',
          icon: AppIcons.calendar,
          errorText: _err['dl_valid_till'] ?? fieldError('dl_valid_till'),
          onTap: () async {
            final now = DateTime.now();
            final d = await pickDate(
              context,
              initial: _validTill ?? now.add(const Duration(days: 365 * 5)),
              first: now,
            );
            if (d != null) setState(() => _validTill = d);
          },
        ),
        FileSlot(
          label: 'Drug licence',
          file: _file,
          onPick: (f) => setState(() => _file = f),
          errorText: _err['file'] ?? fieldError('file'),
        ),
      ],
    );
  }
}

/// The customer's inbox: approvals, corrections, visits, store live.
class CustomerInboxScreen extends ConsumerWidget {
  const CustomerInboxScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final inbox = ref.watch(customerInboxProvider);
    return PageBody(
      onRefresh: () async {
        ref.invalidate(customerInboxProvider);
        await ref.read(customerInboxProvider.future);
      },
      children: [
        PageHeader(
          'Updates',
          onBack: () => Navigator.of(context).maybePop(),
          trailing: (inbox.value?.unread ?? 0) > 0
              ? TextLink(
                  label: 'Mark all read',
                  onTap: () async {
                    await ref.read(trackApiProvider).post<dynamic>('/partner/notifications/read-all');
                    ref.invalidate(customerInboxProvider);
                  },
                )
              : null,
        ),
        ...inbox.when(
          skipLoadingOnReload: true,
          loading: () => [const SkeletonScope(child: SkeletonRows(count: 4, lead: BoneLead.tile, badge: false))],
          error: (_, _) => [
            const SizedBox(height: Space.xl),
            const MessageBlock(icon: AppIcons.alert, title: "Couldn't load updates", body: 'Pull down to try again.'),
          ],
          data: (d) => d.items.isEmpty
              ? [
                  const SizedBox(height: Space.xl),
                  const MessageBlock(
                    icon: AppIcons.bell,
                    title: 'No updates yet',
                    body: "We'll let you know here when something changes.",
                  ),
                ]
              : [
                  GroupedList(
                    children: [
                      for (final n in d.items)
                        ListRow(
                          title: n.title,
                          subtitle: [if (n.body != null) n.body!, if (n.at != null) formatDate(n.at!)].join(' · '),
                          leading: IconTile(
                            AppIcons.bell,
                            color: n.read ? context.colors.textTertiary : context.colors.accent,
                            background: n.read ? context.fieldFill : context.colors.accentTint,
                          ),
                          onTap: n.read
                              ? null
                              : () async {
                                  await ref.read(trackApiProvider).post<dynamic>('/partner/notifications/${n.id}/read');
                                  ref.invalidate(customerInboxProvider);
                                },
                        ),
                    ],
                  ),
                ],
        ),
      ],
    );
  }
}

/// What the partner has sent for one step, read-only.
class CustomerDetailsScreen extends ConsumerWidget {
  const CustomerDetailsScreen({super.key, required this.step});

  final StepKey step;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(partnerMeProvider).value;
    final mine = me?.myTurn == step;
    return PageBody(
      onRefresh: () async => ref.read(partnerRevisionProvider.notifier).bump(),
      bottom: me != null && mine
          ? ActionBar(
              children: [
                AppButton(
                  label: me.fixing ? 'Correct' : 'Continue',
                  onPressed: () async {
                    final saved = await pushForm<bool>(context, partnerFormFor(me, step));
                    if (saved == true) ref.read(partnerRevisionProvider.notifier).bump();
                  },
                ),
              ],
            )
          : null,
      children: [
        PageHeader(step.title, onBack: () => Navigator.of(context).maybePop()),
        if (me == null)
          const SkeletonScope(child: SkeletonCard(lines: 5))
        else
          ...switch (step) {
            StepKey.storeBasics => storeDetails(me.store),
            StepKey.ownerDocuments => ownerDetails(me.owner, me.documents),
            StepKey.drugLicence => drugLicenceDetails(me.drugLicence),
            _ => const <Widget>[],
          },
      ],
    );
  }
}

/// Rows on the partner's home for each step they have sent.
class PartnerDetailsList extends ConsumerWidget {
  const PartnerDetailsList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(partnerMeProvider).value;
    if (me == null) return const SizedBox.shrink();
    final rows = <(StepKey, String)>[
      if (me.store.name != null) (StepKey.storeBasics, me.store.name!),
      if (me.owner.name != null || me.documents.isNotEmpty)
        (StepKey.ownerDocuments, '${me.documents.length} ${me.documents.length == 1 ? 'document' : 'documents'}'),
      // the fee row appears once paying is open (documents verified) or there is a payment to show
      if (me.payment case final pay? when pay.required && (pay.canPay || pay.paidVerified > 0 || pay.paidPending > 0))
        (
          StepKey.payment,
          !pay.set ? 'Fee not set yet' : (pay.balance! <= 0 ? 'Paid in full' : '${rupees(pay.balance!)} left'),
        ),
      if (!me.drugLicence.isEmpty) (StepKey.drugLicence, me.drugLicence.number!),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionLabel('Your details'),
        GroupedList(
          children: [
            for (final (k, sub) in rows)
              ListRow(
                title: k.title,
                subtitle: sub,
                trailing: AppIcon(AppIcons.right, size: Sizes.iconSmall, color: context.colors.textTertiary),
                onTap: () => pushForm<void>(
                  context,
                  k == StepKey.payment ? const PartnerPaymentScreen() : CustomerDetailsScreen(step: k),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
