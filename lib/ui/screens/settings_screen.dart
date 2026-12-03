import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../data/store.dart';
import '../../services/auth_service.dart';
import '../../services/backup_service.dart';
import '../../services/settings.dart';
import '../widgets/common.dart';
import 'forms.dart';
import 'lock_screen.dart';
import 'profits_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppSettings>();
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 32),
        children: [
          const _DriveCard(),
          const SizedBox(height: 18),
          const _Group('المكاسب'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: ListTile(
              leading: const Icon(Icons.savings_outlined, color: AppColors.green),
              title: const Text('المكاسب', style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: const Text('مكسب كل مادة والمكسب الكلي، بالرقم السري أو البصمة'),
              trailing: const Icon(Icons.lock_outline_rounded, size: 20, color: AppColors.muted),
              onTap: () => openProfits(context),
            ),
          ),
          const SizedBox(height: 18),
          const _Group('الأمان'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(children: [
              SwitchListTile(
                title: const Text('الدخول بالبصمة'),
                subtitle: const Text('مع الرقم السري كبديل'),
                value: settings.biometric,
                onChanged: (v) => settings.biometric = v,
              ),
              SwitchListTile(
                title: const Text('قفل تلقائي'),
                subtitle: const Text('بعد دقيقة من الخروج من التطبيق'),
                value: settings.autoLock,
                onChanged: (v) => settings.autoLock = v,
              ),
              ListTile(
                title: const Text('تغيير الرقم السري'),
                trailing: const Icon(Icons.chevron_left_rounded),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (c) => LockScreen(
                      setup: true,
                      onUnlocked: () {
                        Navigator.pop(c);
                        showMessage(context, 'اتغير الرقم السري');
                      },
                    ),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          const _Group('أسعار الورقة (البيع والتكلفة)'),
          const _PricesCard(),
          const SizedBox(height: 18),
          const _Group('التنبيهات والأصوات'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(children: [
              SwitchListTile(
                title: const Text('أصوات التطبيق'),
                subtitle: const Text('صوت عند الحفظ والتحصيل والتنبيه'),
                value: settings.sounds,
                onChanged: (v) => settings.sounds = v,
              ),
              SwitchListTile(
                title: const Text('إشعارات على الموبايل'),
                subtitle: const Text('للفلوس المتأخرة والأوردرات المتأخرة'),
                value: settings.pushAlerts,
                onChanged: (v) => settings.pushAlerts = v,
              ),
              _NumberTile(
                title: 'نبهني لو المدرس متأخر أكتر من',
                value: settings.overdueDays,
                unit: 'يوم',
                onChanged: (v) => settings.overdueDays = v,
              ),
              _NumberTile(
                title: 'نبهني لو الأوردر في المطبعة أكتر من',
                value: settings.shopLateDays,
                unit: 'يوم',
                onChanged: (v) => settings.shopLateDays = v,
              ),
            ]),
          ),
          const SizedBox(height: 18),
          const _Group('بيانات الكشوفات'),
          const _BusinessCard(),
          const SizedBox(height: 18),
          const _Group('تصفير البرنامج'),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: ListTile(
              leading: const Icon(Icons.delete_forever_rounded, color: AppColors.red),
              title: const Text('تصفير البرنامج', style: TextStyle(color: AppColors.red, fontWeight: FontWeight.w600)),
              subtitle: const Text('يمسح كل المدرسين والمواد والدفعات والفلوس'),
              onTap: () => _resetApp(context),
            ),
          ),
          const SizedBox(height: 24),
          AppCard(
            child: Row(children: [
              const AppLogo(size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text(appName, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  const Text('إدارة وحسابات تصوير المذكرات', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  const SizedBox(height: 2),
                  Text('Version 1.0 · Developed by $developerName', textDirection: TextDirection.ltr, style: const TextStyle(color: AppColors.inkSoft, fontSize: 11.5)),
                ]),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// PIN, then a confirmation, then a safety copy, then wipe.
Future<void> _resetApp(BuildContext context) async {
  final pin = await showDialog<String>(context: context, builder: (_) => const _PinDialog());
  if (pin == null || !context.mounted) return;
  if (!await context.read<AuthService>().checkPin(pin)) {
    if (context.mounted) showMessage(context, 'الرقم السري غلط');
    return;
  }
  if (!context.mounted) return;
  final ok = await confirm(
    context,
    'تأكيد تصفير البرنامج',
    'كل البيانات هتتمسح من الموبايل: المدرسين والمواد والدفعات والمدفوعات والإشعارات. الإعدادات والرقم السري هيفضلوا زي ما هما.\n\nهتتحفظ نسخة من البيانات الحالية قبل المسح، وتقدر ترجعها من "استرجاع من Drive".',
    ok: 'امسح كل حاجة',
    danger: true,
  );
  if (!ok || !context.mounted) return;
  final backup = context.read<BackupService>();
  final store = context.read<AppStore>();
  bool onDrive;
  try {
    onDrive = await backup.safetyBackup();
  } catch (e) {
    if (context.mounted) showMessage(context, 'معرفتش أحفظ نسخة قبل المسح، فما مسحتش حاجة');
    return;
  }
  await store.resetAll();
  if (context.mounted) {
    showMessage(context, onDrive ? 'اتصفّر البرنامج، والنسخة القديمة محفوظة على Drive' : 'اتصفّر البرنامج، والنسخة القديمة محفوظة على الموبايل');
  }
}

class _PinDialog extends StatefulWidget {
  const _PinDialog();
  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('اكتب الرقم السري'),
        content: TextField(
          controller: _c,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          decoration: const InputDecoration(hintText: '••••'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, _c.text), child: const Text('متابعة')),
        ],
      );
}

class _Group extends StatelessWidget {
  final String text;
  const _Group(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.muted)),
      );
}

class _DriveCard extends StatelessWidget {
  const _DriveCard();

  @override
  Widget build(BuildContext context) {
    final backup = context.watch<BackupService>();
    final settings = context.watch<AppSettings>();
    final last = settings.lastBackup;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(color: AppColors.mint.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
            child: Icon(settings.driveEnabled ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, color: AppColors.mint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('مزامنة Google Drive', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
              Text(settings.driveEnabled ? settings.driveAccount : 'مش متوصل لسه', style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 12)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          _Info('آخر نسخة', last == null ? 'لسه' : '${relativeDay(last)} ${timeOf(last)}'),
          const SizedBox(width: 8),
          _Info('الحالة', switch (backup.state) {
            SyncState.syncing => 'جاري الرفع...',
            SyncState.ok || SyncState.idle => 'متزامن',
            SyncState.error => 'هيحاول تاني',
            SyncState.needsSignIn => 'محتاج تسجيل دخول',
            SyncState.off => 'على الموبايل بس',
          }),
        ]),
        const SizedBox(height: 12),
        const Text(
          'أي تعديل بيترفع تلقائي على Drive بعد ثواني، ونسخة يومية بتتحفظ لآخر 30 يوم. لو غيرت الموبايل، سجل بنفس الحساب واسترجع آخر نسخة.',
          style: TextStyle(color: AppColors.onNavyMuted, fontSize: 12, height: 1.6),
        ),
        if (backup.state == SyncState.error && backup.lastError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(backup.lastError!, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFFFC9A8), fontSize: 11)),
          ),
        const SizedBox(height: 14),
        if (!settings.driveEnabled || backup.state == SyncState.needsSignIn)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: AppColors.navyInk),
            onPressed: () async {
              if (!backup.driveConfigured) {
                await showDialog<void>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('ربط Google Drive'),
                    content: const Text('المزامنة المباشرة مع Drive لسه محتاجة إعداد Google Cloud.\n\nلحد ده، بياناتك بتتحفظ لوحدها على حساب جوجل بتاع الموبايل عن طريق أندرويد، وبترجع لوحدها لو نزّلت التطبيق تاني أو غيرت الموبايل. اتأكد إن النسخ الاحتياطي من جوجل شغال في إعدادات الموبايل.\n\nوتقدر كمان تعمل "تصدير نسخة" تحت وتحفظ الملف على Drive بإيدك.'),
                    actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('تمام'))],
                  ),
                );
                return;
              }
              final ok = await backup.connectDrive();
              if (!context.mounted) return;
              if (ok) {
                showMessage(context, 'اتربط Drive، جاري رفع أول نسخة');
                await backup.backupNow(interactive: true);
              } else {
                final err = backup.lastError ?? '';
                if (err.contains('canceled')) {
                  showMessage(context, 'اتلغى الربط');
                } else {
                  await showDialog<void>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('الربط ما تمش'),
                      content: SelectableText(
                        'غالباً إعداد Google Cloud ناقص: اتأكد إن الـ Android client فيه اسم الباكدج والـ SHA-1 الصح، وإن Drive API متفعّل، وإن إيميلك مضاف في Test users.\n\nتفاصيل الخطأ:\n$err',
                      ),
                      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('تمام'))],
                    ),
                  );
                }
              }
            },
            icon: const Icon(Icons.login_rounded),
            label: const Text('ربط حساب جوجل'),
          )
        else
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.teal, foregroundColor: AppColors.navyInk),
            onPressed: backup.state == SyncState.syncing
                ? null
                : () async {
                    final ok = await backup.backupNow(interactive: true);
                    if (context.mounted) showMessage(context, ok ? 'تم، البيانات في أمان على Drive' : 'الرفع ما تمش، هيحاول تاني لوحده');
                  },
            icon: const Icon(Icons.cloud_upload_outlined),
            label: Text(backup.state == SyncState.syncing ? 'جاري الرفع...' : 'اعمل نسخة دلوقتي'),
          ),
        const SizedBox(height: 8),
        Row(children: [
          if (settings.driveEnabled)
            Expanded(
              child: TextButton(
                onPressed: () => _restoreFromDrive(context),
                child: const Text('استرجاع من Drive', style: TextStyle(color: Colors.white)),
              ),
            ),
          Expanded(
            child: TextButton(
              onPressed: () => _localMenu(context),
              child: const Text('تصدير / استيراد ملف', style: TextStyle(color: Colors.white)),
            ),
          ),
          if (settings.driveEnabled)
            Expanded(
              child: TextButton(
                onPressed: () async {
                  if (await confirm(context, 'فصل Drive', 'المزامنة هتقف، والبيانات هتفضل على الموبايل.', ok: 'فصل')) {
                    await backup.disconnectDrive();
                  }
                },
                child: const Text('فصل الحساب', style: TextStyle(color: AppColors.onNavyMuted)),
              ),
            ),
        ]),
      ]),
    );
  }

  Future<void> _restoreFromDrive(BuildContext context) async {
    final backup = context.read<BackupService>();
    try {
      final files = await backup.listDriveBackups();
      if (!context.mounted) return;
      if (files.isEmpty) {
        showMessage(context, 'مفيش نسخ على Drive لسه');
        return;
      }
      final id = await showModalBottomSheet<String>(
        context: context,
        builder: (c) => SafeArea(
          child: ListView(shrinkWrap: true, children: [
            const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text('اختار النسخة', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600))),
            for (final f in files)
              ListTile(
                leading: const Icon(Icons.history_rounded),
                title: Text(f.name == 'latest.db' ? 'آخر نسخة' : f.name!.replaceAll('daily-', 'نسخة يوم ').replaceAll('.db', '')),
                subtitle: f.modifiedTime == null ? null : Text('${longDate(f.modifiedTime!.toLocal())} ${timeOf(f.modifiedTime!.toLocal())}'),
                onTap: () => Navigator.pop(c, f.id),
              ),
          ]),
        ),
      );
      if (id == null || !context.mounted) return;
      if (!await confirm(context, 'استرجاع النسخة', 'البيانات اللي على الموبايل هتتبدل بالنسخة دي (بنحتفظ بنسخة من الحالية على الموبايل احتياطي).', ok: 'استرجاع')) return;
      await backup.restoreFromDrive(id);
      if (context.mounted) showMessage(context, 'تم الاسترجاع');
    } catch (e) {
      if (context.mounted) showMessage(context, 'الاسترجاع ما تمش: $e');
    }
  }

  void _localMenu(BuildContext context) {
    final backup = context.read<BackupService>();
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: const Text('تصدير نسخة'),
            subtitle: const Text('ابعت ملف البيانات لنفسك على واتساب أو احفظه على Drive'),
            onTap: () async {
              Navigator.pop(c);
              await backup.exportFile();
            },
          ),
          ListTile(
            leading: const Icon(Icons.file_open_outlined),
            title: const Text('استيراد نسخة'),
            subtitle: const Text('افتح ملف نسخة احتياطية واسترجع منه'),
            onTap: () async {
              Navigator.pop(c);
              if (!await confirm(context, 'استيراد نسخة', 'البيانات الحالية هتتبدل بالملف اللي هتختاره.', ok: 'اختار الملف')) return;
              try {
                final ok = await backup.importFile();
                if (ok && context.mounted) showMessage(context, 'تم الاسترجاع من الملف');
              } catch (e) {
                if (context.mounted) showMessage(context, 'الملف ده مش نسخة صالحة');
              }
            },
          ),
        ]),
      ),
    );
  }
}

class _Info extends StatelessWidget {
  final String label;
  final String value;
  const _Info(this.label, this.value);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: AppColors.onNavyMuted, fontSize: 11)),
            Text(value, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

class _PricesCard extends StatefulWidget {
  const _PricesCard();
  @override
  State<_PricesCard> createState() => _PricesCardState();
}

class _PricesCardState extends State<_PricesCard> {
  late final AppSettings s = context.read<AppSettings>();
  late final _sd = TextEditingController(text: Money.price(s.sellDouble));
  late final _cd = TextEditingController(text: Money.price(s.costDouble));
  late final _ss = TextEditingController(text: Money.price(s.sellSingle));
  late final _cs = TextEditingController(text: Money.price(s.costSingle));

  void _save() {
    s.setPrices(
      sellDouble: Money.parse(_sd.text),
      costDouble: Money.parse(_cd.text),
      sellSingle: Money.parse(_ss.text),
      costSingle: Money.parse(_cs.text),
    );
  }

  Widget _f(TextEditingController c) => SizedBox(
        width: 78,
        child: TextField(
          controller: c,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => _save(),
          style: const TextStyle(fontWeight: FontWeight.w600),
          decoration: const InputDecoration(isDense: true, fillColor: AppColors.ground, border: OutlineInputBorder(borderSide: BorderSide.none)),
        ),
      );

  @override
  Widget build(BuildContext context) => AppCard(
        child: Column(children: [
          const Row(children: [
            Expanded(child: SizedBox()),
            SizedBox(width: 78, child: Text('بيع', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 12))),
            SizedBox(width: 8),
            SizedBox(width: 78, child: Text('تكلفة', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 12))),
          ]),
          const SizedBox(height: 6),
          Row(children: [const Expanded(child: Text('وشين', style: TextStyle(fontWeight: FontWeight.w600))), _f(_sd), const SizedBox(width: 8), _f(_cd)]),
          const SizedBox(height: 8),
          Row(children: [const Expanded(child: Text('وش واحد', style: TextStyle(fontWeight: FontWeight.w600))), _f(_ss), const SizedBox(width: 8), _f(_cs)]),
          const SizedBox(height: 8),
          const Text('بتتحط تلقائي في أي دفعة جديدة، وتقدر تغيرها في الدفعة نفسها.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
        ]),
      );
}

class _NumberTile extends StatelessWidget {
  final String title;
  final int value;
  final String unit;
  final ValueChanged<int> onChanged;
  const _NumberTile({required this.title, required this.value, required this.unit, required this.onChanged});

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(title, style: const TextStyle(fontSize: 14)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'أقل', onPressed: value > 1 ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove_circle_outline)),
          Text('$value $unit', style: const TextStyle(fontWeight: FontWeight.w700)),
          IconButton(tooltip: 'أكتر', onPressed: () => onChanged(value + 1), icon: const Icon(Icons.add_circle_outline)),
        ]),
      );
}

class _BusinessCard extends StatelessWidget {
  const _BusinessCard();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppSettings>();
    final hasLogo = s.logoPath.isNotEmpty && File(s.logoPath).existsSync();
    return AppCard(
      onTap: () => showSheet<void>(context, const _BusinessForm()),
      child: Row(children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFF9AA8C0))),
          clipBehavior: Clip.antiAlias,
          child: hasLogo ? Image.file(File(s.logoPath), fit: BoxFit.cover) : const Center(child: Text('الشعار', style: TextStyle(fontSize: 11, color: AppColors.muted))),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.businessName.isEmpty ? 'اكتب اسم المكتبة' : s.businessName, style: const TextStyle(fontWeight: FontWeight.w600)),
            const Text('بيظهر في كل كشف حساب وصورة', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
        ),
        const Icon(Icons.edit_outlined, color: AppColors.blue),
      ]),
    );
  }
}

class _BusinessForm extends StatefulWidget {
  const _BusinessForm();
  @override
  State<_BusinessForm> createState() => _BusinessFormState();
}

class _BusinessFormState extends State<_BusinessForm> {
  late final AppSettings s = context.read<AppSettings>();
  late final _name = TextEditingController(text: s.businessName);
  late final _phone = TextEditingController(text: s.businessPhone);

  Future<void> _pickLogo() async {
    final x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512);
    if (x == null) return;
    final dir = await getApplicationDocumentsDirectory();
    final dest = p.join(dir.path, 'logo${p.extension(x.path)}');
    await File(x.path).copy(dest);
    PaintingBinding.instance.imageCache.clear();
    s.logoPath = dest;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => SheetForm(
        title: 'بيانات الكشوفات',
        action: 'حفظ',
        onSubmit: () {
          s.businessName = _name.text.trim();
          s.businessPhone = _phone.text.trim();
          Navigator.pop(context);
        },
        children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'اسم المكتبة أو اسمك')),
          const SizedBox(height: 12),
          TextField(controller: _phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'رقم التليفون'), textDirection: TextDirection.ltr),
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: _pickLogo, icon: const Icon(Icons.image_outlined), label: Text(s.logoPath.isEmpty ? 'اختار الشعار' : 'تغيير الشعار')),
        ],
      );
}
