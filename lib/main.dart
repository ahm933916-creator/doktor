import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'database.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ClinicDatabase.instance.initialize();
  final settings = await ClinicDatabase.instance.getSettings();
  clinicDarkMode.value = (settings['dark_mode'] ?? 'false') == 'true';
  clinicThemeStyle.value = settings['theme_style'] ?? 'main';
  runApp(const ClinicApp());
}

final ValueNotifier<bool> clinicDarkMode = ValueNotifier<bool>(false);
final ValueNotifier<String> clinicThemeStyle = ValueNotifier<String>('main');
final ValueNotifier<int> clinicSettingsRevision = ValueNotifier<int>(0);
Color get navy =>
    clinicDarkMode.value ? const Color(0xFF163A32) : Colors.white;
Color get card =>
    clinicDarkMode.value ? const Color(0xFF24483F) : const Color(0xFFE8ECEA);
const primary = Color(0xFF024A3C), gold = Color(0xFFD8B23F);
const positive = Color(0xFF168447), negative = Color(0xFFC0392B);
const muted = Color(0xFF6D817B);

Future<Map<String, Object?>?> showSearchablePicker(
    BuildContext context,
    String title,
    List<Map<String, Object?>> values,
    String Function(Map<String, Object?>) label) async {
  final search = TextEditingController();
  final result = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(builder: (context, setDialogState) {
          final q = search.text.trim().toLowerCase();
          final filtered = values
              .where((item) => label(item).toLowerCase().contains(q))
              .toList();
          return Directionality(
              textDirection: ui.TextDirection.rtl,
              child: AlertDialog(
                backgroundColor: card,
                title: Text(title),
                content: SizedBox(
                    width: 430,
                    height: 430,
                    child: Column(children: [
                      TextField(
                          controller: search,
                          autofocus: true,
                          onChanged: (_) => setDialogState(() {}),
                          decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'اكتب حرفاً أو كلمة للبحث')),
                      const SizedBox(height: 8),
                      Expanded(
                          child: filtered.isEmpty
                              ? const Center(child: Text('لا توجد نتائج'))
                              : ListView.builder(
                                  itemCount: filtered.length,
                                  itemBuilder: (_, i) => ListTile(
                                      title: Text(label(filtered[i])),
                                      onTap: () => Navigator.pop(
                                          dialogContext, filtered[i])))),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('إلغاء'))
                ],
              ));
        });
      });
  search.dispose();
  return result;
}

Future<void> addExpenseFromDashboard(BuildContext context) async {
  final categories = await ClinicDatabase.instance.listExpenseCategories();
  if (!context.mounted) return;
  if (categories.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('أضف مصروفاً محفوظاً أولاً من صفحة المصروفات')));
    return;
  }
  Map<String, Object?> selected = categories.first;
  final amount =
      TextEditingController(text: '${selected['default_amount'] ?? 0}');
  final note = TextEditingController();
  DateTime spentAt = DateTime.now();
  final key = GlobalKey<FormState>();
  final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
          builder: (c, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                  backgroundColor: card,
                  title: const Text('إضافة مصروف'),
                  content: Form(
                      key: key,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        ListTile(
                            title: Text('المصروف: ${selected['name']}'),
                            trailing: const Icon(Icons.search),
                            onTap: () async {
                              final v = await showSearchablePicker(
                                  c,
                                  'اختيار المصروف',
                                  categories,
                                  (x) =>
                                      '${x['name']} — ${x['default_amount'] ?? 0}');
                              if (v != null)
                                sd(() {
                                  selected = v;
                                  amount.text = '${v['default_amount'] ?? 0}';
                                });
                            }),
                        TextFormField(
                            controller: amount,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration:
                                const InputDecoration(labelText: 'التكلفة'),
                            validator: (v) => double.tryParse(v ?? '') == null
                                ? 'أدخل تكلفة صحيحة'
                                : null),
                        TextField(
                            controller: note,
                            decoration:
                                const InputDecoration(labelText: 'ملاحظات')),
                        ListTile(
                            title: const Text('التاريخ والوقت'),
                            subtitle: Text(
                                DateFormat('yyyy-MM-dd HH:mm').format(spentAt)),
                            onTap: () async {
                              final d = await chooseDateTime(c, spentAt);
                              if (d != null) sd(() => spentAt = d);
                            }),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          if (key.currentState!.validate())
                            Navigator.pop(c, true);
                        },
                        child: const Text('حفظ'))
                  ],
                ),
              )));
  if (ok == true)
    await ClinicDatabase.instance.addExpense(
        '${selected['name']}', double.parse(amount.text), note.text, spentAt);
  amount.dispose();
  note.dispose();
}

Future<DateTime?> chooseDateTime(BuildContext context, DateTime initial) async {
  final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1460)));
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
      context: context, initialTime: TimeOfDay.fromDateTime(initial));
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

class ClinicApp extends StatelessWidget {
  const ClinicApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
      valueListenable: clinicThemeStyle,
      builder: (context, style, _) {
        final dark = clinicDarkMode.value;
        final seed = style == 'main'
            ? const Color(0xFF024A3C)
            : style == 'green'
            ? const Color(0xFF2E7D52)
            : style == 'blue'
                ? const Color(0xFF1976D2)
                : style == 'pink'
                    ? const Color(0xFFD85C9A)
                    : primary;
        final background = style == 'main'
            ? (dark ? const Color(0xFF163A32) : Colors.white)
            : style == 'green'
            ? const Color(0xFF10291D)
            : style == 'blue'
                ? const Color(0xFFF2F7FF)
                : style == 'pink'
                    ? const Color(0xFFFFF3F8)
                    : (dark
                        ? const Color(0xFF152D3D)
                        : const Color(0xFFF4F6F8));
        final surface = style == 'main'
            ? (dark ? const Color(0xFF24483F) : const Color(0xFFE8ECEA))
            : style == 'green'
            ? const Color(0xFF1D4430)
            : style == 'blue'
                ? Colors.white
                : style == 'pink'
                    ? const Color(0xFFFFE4F0)
                    : (dark ? const Color(0xFF203D50) : Colors.white);
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'إدارة العيادة',
          theme: ThemeData(
              useMaterial3: true,
              fontFamily: 'Arial',
              scaffoldBackgroundColor: background,
              colorScheme: ColorScheme.fromSeed(
                  seedColor: seed,
                  brightness: dark ? Brightness.dark : Brightness.light,
                  surface: surface).copyWith(
                      primary: primary,
                      secondary: gold,
                      error: negative,
                      surface: surface,
                      onSurface: dark ? Colors.white : Colors.black,
                      onPrimary: Colors.white),
              appBarTheme: AppBarTheme(
                  backgroundColor: dark ? const Color(0xFF163A32) : Colors.white,
                  foregroundColor: dark ? Colors.white : Colors.black,
                  elevation: 0,
                  centerTitle: true),
              inputDecorationTheme: InputDecorationTheme(
                  filled: true,
                  fillColor: surface,
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: muted)))),
          home: const LoginPage(),
        );
      });
}

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final user = TextEditingController(), pass = TextEditingController();
  bool busy = false, obscure = true;
  String? error;
  Future<void> login() async {
    setState(() {
      busy = true;
      error = null;
    });
    final result =
        await ClinicDatabase.instance.authenticate(user.text, pass.text);
    if (!mounted) return;
    setState(() => busy = false);
    if (result == null) {
      setState(() => error = 'اسم المستخدم أو كلمة المرور غير صحيحة');
      return;
    }
    Navigator.pushReplacement(context,
        MaterialPageRoute(builder: (_) => ClinicHomePage(user: result)));
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
          body: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 430),
                      child: Card(
                          color: card,
                          child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const CircleAvatar(
                                        radius: 42,
                                        backgroundColor: primary,
                                        child: Icon(Icons.medical_services,
                                            size: 42)),
                                    const SizedBox(height: 18),
                                    const Text('تسجيل الدخول',
                                        style: TextStyle(
                                            fontSize: 27,
                                            fontWeight: FontWeight.bold)),
                                    const SizedBox(height: 8),
                                    const Text('نظام إدارة العيادة',
                                        style: TextStyle(color: muted)),
                                    const SizedBox(height: 24),
                                    TextField(
                                        controller: user,
                                        decoration: const InputDecoration(
                                            labelText: 'اسم المستخدم',
                                            prefixIcon: Icon(Icons.person))),
                                    const SizedBox(height: 12),
                                    TextField(
                                        controller: pass,
                                        obscureText: obscure,
                                        decoration: InputDecoration(
                                            labelText: 'كلمة المرور',
                                            prefixIcon: const Icon(Icons.lock),
                                            suffixIcon: IconButton(
                                                icon: Icon(obscure
                                                    ? Icons.visibility
                                                    : Icons.visibility_off),
                                                onPressed: () => setState(
                                                    () => obscure = !obscure))),
                                        onSubmitted: (_) => login()),
                                    if (error != null)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(top: 10),
                                          child: Text(error!,
                                              style: const TextStyle(
                                                  color: negative))),
                                    const SizedBox(height: 18),
                                    SizedBox(
                                        width: double.infinity,
                                        child: FilledButton(
                                            style: FilledButton.styleFrom(
                                                backgroundColor: primary,
                                                padding:
                                                    const EdgeInsets.all(15)),
                                            onPressed: busy ? null : login,
                                            child: Text(busy
                                                ? 'جارٍ التحقق...'
                                                : 'دخول'))),
                                    const SizedBox(height: 16),
                                    const Text(
                                        'حساب الطبيب: اسم المستخدم 123 / كلمة المرور 123',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            color: gold, fontSize: 12)),
                                    const Text(
                                        'حساب السكرتير: اسم المستخدم 456 / كلمة المرور 456',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            color: gold, fontSize: 12)),
                                    const SizedBox(height: 8),
                                    const Text(
                                        'هذه كلمات مرور بسيطة؛ غيّرها قبل حفظ بيانات المرضى الحقيقية.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            color: muted, fontSize: 11)),
                                  ]))))))));
}

class ClinicHomePage extends StatefulWidget {
  final Map<String, Object?> user;
  const ClinicHomePage({super.key, required this.user});
  @override
  State<ClinicHomePage> createState() => _ClinicHomePageState();
}

class _ClinicHomePageState extends State<ClinicHomePage> {
  int selected = 0;
  void changed() => setState(() {});
  @override
  Widget build(BuildContext context) {
    final role = '${widget.user['role']}';
    final pages = [
      DashboardPage(onNavigate: (i) => setState(() => selected = i)),
      PatientsPage(
          onChanged: changed, userName: '${widget.user['display_name']}'),
      AppointmentsPage(onChanged: changed),
      FinancePage(),
      MedicalConditionsPage(),
      ExpensesPage(),
      SettingsPage(isAdmin: role == 'مدير / طبيب'),
    ];
    return Directionality(
        textDirection: ui.TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
              title: Text('إدارة العيادة — ${widget.user['display_name']}'),
              actions: [
                Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Center(
                        child:
                            Text(role, style: const TextStyle(fontSize: 12)))),
                IconButton(
                    onPressed: () => Navigator.pushReplacement(context,
                        MaterialPageRoute(builder: (_) => const LoginPage())),
                    icon: const Icon(Icons.logout))
              ]),
          body: IndexedStack(index: selected, children: pages),
          bottomNavigationBar: NavigationBar(
              backgroundColor: card,
              indicatorColor: primary.withValues(alpha: .25),
              selectedIndex: selected,
              onDestinationSelected: (i) => setState(() => selected = i),
              destinations: const [
                NavigationDestination(
                    icon: Icon(Icons.dashboard), label: 'الرئيسية'),
                NavigationDestination(
                    icon: Icon(Icons.people), label: 'المرضى'),
                NavigationDestination(
                    icon: Icon(Icons.calendar_month), label: 'المواعيد'),
                NavigationDestination(
                    icon: Icon(Icons.receipt_long), label: 'الفواتير'),
                NavigationDestination(
                    icon: Icon(Icons.medical_information), label: 'الحالات'),
                NavigationDestination(
                    icon: Icon(Icons.money_off), label: 'المصروفات'),
                NavigationDestination(
                    icon: Icon(Icons.settings), label: 'الإعدادات'),
              ]),
        ));
  }
}

class DashboardPage extends StatefulWidget {
  final ValueChanged<int> onNavigate;
  const DashboardPage({super.key, required this.onNavigate});
  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  DateTime from = DateTime.now(), to = DateTime.now();
  Future<void> pickRange() async {
    final a = await showDatePicker(
        context: context,
        initialDate: from,
        firstDate: DateTime(2000),
        lastDate: DateTime.now().add(const Duration(days: 1460)));
    if (a == null || !mounted) return;
    final b = await showDatePicker(
        context: context,
        initialDate: to.isBefore(a) ? a : to,
        firstDate: a,
        lastDate: DateTime.now().add(const Duration(days: 1460)));
    if (b != null)
      setState(() {
        from = a;
        to = b;
      });
  }

  String money(Object? v) => ((v as num?) ?? 0).toStringAsFixed(2);
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
      future: Future.wait([
        ClinicDatabase.instance.dashboardCounts(),
        ClinicDatabase.instance.listAppointments(),
        ClinicDatabase.instance.financeTotals(from: from, to: to)
      ]).then((v) => {'counts': v[0], 'appointments': v[1], 'totals': v[2]}),
      builder: (context, snap) {
        final data = snap.data ?? {};
        final counts = (data['counts'] as Map<String, int>?) ?? {};
        final appointments =
            (data['appointments'] as List<Map<String, Object?>>?) ?? [];
        final totals = (data['totals'] as Map<String, double>?) ?? {};
        final now = DateTime.now();
        final upcoming = appointments
            .where((a) =>
                DateTime.parse('${a['starts_at']}').isAfter(now) &&
                a['status'] != 'ملغي')
            .toList();
        return ListView(padding: const EdgeInsets.all(16), children: [
          const Text('لوحة التحكم',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: primary),
                onPressed: () => widget.onNavigate(2),
                icon: const Icon(Icons.event_available),
                label: const Text('حجز موعد')),
            OutlinedButton.icon(
                onPressed: () => widget.onNavigate(3),
                icon: const Icon(Icons.receipt_long),
                label: const Text('فاتورة جديدة')),
            OutlinedButton.icon(
                onPressed: () => addExpenseFromDashboard(context),
                icon: const Icon(Icons.money_off),
                label: const Text('مصروف جديد')),
          ]),
          const SizedBox(height: 12),
          Card(
              color: card,
              child: ListTile(
                  leading: const Icon(Icons.date_range, color: gold),
                  title: const Text('التقرير المالي'),
                  subtitle: Text(
                      '${DateFormat('yyyy-MM-dd').format(from)} — ${DateFormat('yyyy-MM-dd').format(to)}'),
                  trailing: IconButton(
                      onPressed: pickRange,
                      icon: const Icon(Icons.edit_calendar, color: gold)))),
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 10, children: [
            StatCard(
                title: 'المرضى',
                value: '${counts['patients'] ?? 0}',
                icon: Icons.people),
            StatCard(
                title: 'المواعيد',
                value: '${counts['appointments'] ?? 0}',
                icon: Icons.today),
            StatCard(
                title: 'الإيرادات',
                value: money(totals['income']),
                icon: Icons.payments),
            StatCard(
                title: 'المصروفات',
                value: money(totals['expenses']),
                icon: Icons.money_off),
            StatCard(
                title: 'الديون',
                value: money(totals['due']),
                icon: Icons.account_balance_wallet),
            StatCard(
                title: 'الخزنة',
                value: ((totals['income'] ?? 0) -
                        (totals['expenses'] ?? 0) -
                        (totals['due'] ?? 0))
                    .toStringAsFixed(2),
                icon: Icons.savings),
          ]),
          const SizedBox(height: 18),
          Card(
            color: card,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('الموعد القادم',
                        style: TextStyle(fontSize: 19, color: gold)),
                    const SizedBox(height: 8),
                    if (upcoming.isEmpty)
                      const Text('لا يوجد موعد قادم')
                    else
                      ListTile(
                        leading: const Icon(Icons.event, color: gold),
                        title: Text('${upcoming.first['patient_name']}'),
                        subtitle: Text(DateFormat('yyyy-MM-dd HH:mm').format(
                            DateTime.parse('${upcoming.first['starts_at']}'))),
                      ),
                  ]),
            ),
          ),
        ]);
      });
}

class PatientsPage extends StatefulWidget {
  final VoidCallback onChanged;
  final String userName;
  const PatientsPage(
      {super.key, required this.onChanged, required this.userName});
  @override
  State<PatientsPage> createState() => _PatientsPageState();
}

class _PatientsPageState extends State<PatientsPage> {
  final search = TextEditingController();
  String sort = 'name';
  Future<List<Map<String, Object?>>>? future;
  void load() => future =
      ClinicDatabase.instance.searchPatients(search.text.trim(), sort: sort);
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> addPatient() async {
    final n = TextEditingController(),
        p = TextEditingController(),
        note = TextEditingController();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
            textDirection: ui.TextDirection.rtl,
            child: AlertDialog(
                backgroundColor: card,
                title: const Text('إضافة مريض'),
                content: Form(
                    key: key,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextFormField(
                          controller: n,
                          decoration:
                              const InputDecoration(labelText: 'اسم المريض'),
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'أدخل الاسم'
                              : null),
                      const SizedBox(height: 8),
                      TextFormField(
                          controller: p,
                          keyboardType: TextInputType.phone,
                          decoration:
                              const InputDecoration(labelText: 'رقم الهاتف'),
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'أدخل الهاتف'
                              : null),
                      const SizedBox(height: 8),
                      TextField(
                          controller: note,
                          decoration: const InputDecoration(
                              labelText: 'ملاحظات أولية')),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        if (key.currentState!.validate())
                          Navigator.pop(ctx, true);
                      },
                      child: const Text('حفظ'))
                ])));
    if (ok == true) {
      try {
        await ClinicDatabase.instance
            .addPatient(n.text.trim(), p.text.trim(), note.text.trim());
        setState(load);
        widget.onChanged();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    n.dispose();
    p.dispose();
    note.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Row(children: [
              Expanded(
                  child: TextField(
                      controller: search,
                      onChanged: (_) => setState(load),
                      decoration: const InputDecoration(
                          hintText: 'ابحث بالاسم أو رقم الهاتف',
                          prefixIcon: Icon(Icons.search)))),
              const SizedBox(width: 8),
              IconButton(
                  onPressed: () => setState(load),
                  tooltip: 'بحث',
                  icon: const Icon(Icons.search, color: gold))
            ])),
        Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: DropdownButtonFormField<String>(
                value: sort,
                decoration: const InputDecoration(labelText: 'ترتيب المرضى'),
                items: const [
                  DropdownMenuItem(value: 'name', child: Text('العرض الكامل')),
                  DropdownMenuItem(value: 'debt', child: Text('الديون الأعلى')),
                  DropdownMenuItem(
                      value: 'appointment', child: Text('المواعيد الأقرب'))
                ],
                onChanged: (v) {
                  if (v != null)
                    setState(() {
                      sort = v;
                      load();
                    });
                })),
        Expanded(
            child: FutureBuilder<List<Map<String, Object?>>>(
                future: future,
                builder: (ctx, s) {
                  if (s.connectionState == ConnectionState.waiting)
                    return const Center(child: CircularProgressIndicator());
                  final list = s.data ?? [];
                  if (list.isEmpty)
                    return const Center(child: Text('لا يوجد مرضى مسجلون'));
                  return ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (ctx, i) {
                        final patient = list[i];
                        return Card(
                            color: card,
                            margin: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 5),
                            child: ListTile(
                              leading: const CircleAvatar(
                                  backgroundColor: primary,
                                  child: Icon(Icons.person)),
                              title: Text('${patient['name']}'),
                              subtitle: Text(
                                  '${patient['phone']} • ملف رقم ${patient['id']}\nالدين: ${((patient['debt'] as num?) ?? 0).toStringAsFixed(2)}${patient['next_appointment'] == null ? '' : ' • الموعد القادم: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse('${patient['next_appointment']}'))}'}'),
                              isThreeLine: true,
                              onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                      builder: (_) => PatientRecordPage(
                                          patient: patient,
                                          author: widget.userName))),
                            ));
                      });
                })),
        Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                        backgroundColor: primary,
                        padding: const EdgeInsets.all(14)),
                    onPressed: addPatient,
                    icon: const Icon(Icons.person_add),
                    label: const Text('إضافة مريض'))))
      ]);
}

class PatientRecordPage extends StatefulWidget {
  final Map<String, Object?> patient;
  final String author;
  const PatientRecordPage(
      {super.key, required this.patient, required this.author});
  @override
  State<PatientRecordPage> createState() => _PatientRecordPageState();
}

class _PatientRecordPageState extends State<PatientRecordPage> {
  Future<List<Map<String, Object?>>>? notes,
      files,
      appointments,
      invoices,
      payments;
  int get id => widget.patient['id'] as int;
  void load() {
    notes = ClinicDatabase.instance.getMedicalNotes(id);
    files = ClinicDatabase.instance.getPatientFiles(id);
    appointments = ClinicDatabase.instance.patientAppointments(id);
    invoices = ClinicDatabase.instance.patientInvoices(id);
    payments = ClinicDatabase.instance.patientPayments(id);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> addNote() async {
    final c = TextEditingController();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
            textDirection: ui.TextDirection.rtl,
            child: AlertDialog(
                backgroundColor: card,
                title: const Text('إضافة ملاحظة طبية'),
                content: TextField(
                    controller: c,
                    maxLines: 5,
                    decoration:
                        const InputDecoration(hintText: 'اكتب الملاحظة')),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () =>
                          Navigator.pop(ctx, c.text.trim().isNotEmpty),
                      child: const Text('حفظ'))
                ])));
    if (ok == true) {
      await ClinicDatabase.instance
          .addMedicalNote(id, c.text.trim(), widget.author);
      setState(load);
    }
    c.dispose();
  }

  Future<void> editPatient() async {
    final n = TextEditingController(text: '${widget.patient['name']}'),
        phone = TextEditingController(text: '${widget.patient['phone']}'),
        notes = TextEditingController(text: '${widget.patient['notes'] ?? ''}');
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => Directionality(
            textDirection: ui.TextDirection.rtl,
            child: AlertDialog(
                backgroundColor: card,
                title: const Text('تعديل بيانات المريض'),
                content: Form(
                    key: key,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextFormField(
                          controller: n,
                          decoration:
                              const InputDecoration(labelText: 'اسم المريض'),
                          validator: (v) =>
                              v == null || v.trim().isEmpty ? 'مطلوب' : null),
                      TextFormField(
                          controller: phone,
                          decoration:
                              const InputDecoration(labelText: 'الهاتف'),
                          validator: (v) =>
                              v == null || v.trim().isEmpty ? 'مطلوب' : null),
                      TextField(
                          controller: notes,
                          decoration:
                              const InputDecoration(labelText: 'ملاحظات'),
                          maxLines: 3)
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        if (key.currentState!.validate())
                          Navigator.pop(c, true);
                      },
                      child: const Text('حفظ'))
                ])));
    if (ok == true) {
      try {
        await ClinicDatabase.instance
            .updatePatient(id, n.text, phone.text, notes.text);
        widget.patient['name'] = n.text.trim();
        widget.patient['phone'] = phone.text.trim();
        widget.patient['notes'] = notes.text.trim();
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    n.dispose();
    phone.dispose();
    notes.dispose();
  }

  Future<void> deletePatientRecord() async {
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                backgroundColor: card,
                title: const Text('حذف المريض'),
                content: const Text(
                    'سيتم حذف المريض وكل مواعيده وفواتيره ودفعاته وصوره. هل أنت متأكد؟'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      style:
                          FilledButton.styleFrom(backgroundColor: negative),
                      child: const Text('حذف'))
                ]));
    if (ok == true) {
      await ClinicDatabase.instance.deletePatient(id);
      if (mounted) Navigator.pop(context, true);
    }
  }

  Future<void> addAppointmentForPatient() async {
    DateTime when = DateTime.now().add(const Duration(hours: 1));
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                    backgroundColor: card,
                    title: const Text('إضافة موعد للمريض'),
                    content: ListTile(
                        title: const Text('التاريخ والوقت'),
                        subtitle:
                            Text(DateFormat('yyyy-MM-dd HH:mm').format(when)),
                        onTap: () async {
                          final d = await chooseDateTime(c, when);
                          if (d != null) sd(() => when = d);
                        }),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('حفظ'))
                    ]))));
    if (ok == true) {
      try {
        await ClinicDatabase.instance.createAppointment(
            '${widget.patient['name']}', '${widget.patient['phone']}', when);
        if (mounted) setState(load);
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> editAppointmentForPatient(Map<String, Object?> item) async {
    DateTime when = DateTime.parse('${item['starts_at']}');
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                    backgroundColor: card,
                    title: const Text('تعديل الموعد'),
                    content: ListTile(
                        title: const Text('التاريخ والوقت'),
                        subtitle:
                            Text(DateFormat('yyyy-MM-dd HH:mm').format(when)),
                        onTap: () async {
                          final d = await chooseDateTime(c, when);
                          if (d != null) sd(() => when = d);
                        }),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('حفظ'))
                    ]))));
    if (ok == true) {
      try {
        await ClinicDatabase.instance.updateAppointment(item['id'] as int,
            '${widget.patient['name']}', '${widget.patient['phone']}', when);
        if (mounted) setState(load);
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> addInvoiceForPatient() async {
    final conditions = await ClinicDatabase.instance.listMedicalConditions();
    if (!mounted) return;
    if (conditions.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('أضف حالة مرضية أولاً')));
      return;
    }
    final selected = <Map<String, Object?>>[];
    DateTime created = DateTime.now();
    final total = TextEditingController(text: '0.00');
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                    backgroundColor: card,
                    title: const Text('إضافة فاتورة للمريض'),
                    content: Form(
                        key: key,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          ...selected.asMap().entries.map((e) => ListTile(
                              title: Text('${e.value['condition_name']}'),
                              subtitle: Text('${e.value['price']}'),
                              trailing: IconButton(
                                  onPressed: () {
                                    sd(() {
                                      selected.removeAt(e.key);
                                      total.text = selected
                                          .fold<double>(
                                              0,
                                              (v, x) =>
                                                  v +
                                                  (x['price'] as num)
                                                      .toDouble())
                                          .toStringAsFixed(2);
                                    });
                                  },
                                  icon: const Icon(Icons.remove_circle,
                                      color: negative)))),
                          OutlinedButton.icon(
                              onPressed: () async {
                                final v = await showSearchablePicker(
                                    c,
                                    'اختيار الحالة',
                                    conditions,
                                    (x) => '${x['name']} — ${x['price']}');
                                if (v != null)
                                  sd(() {
                                    selected.add({
                                      'condition_id': v['id'],
                                      'condition_name': v['name'],
                                      'price': v['price']
                                    });
                                    total.text = selected
                                        .fold<double>(
                                            0,
                                            (v, x) =>
                                                v +
                                                (x['price'] as num).toDouble())
                                        .toStringAsFixed(2);
                                  });
                              },
                              icon: const Icon(Icons.add),
                              label: const Text('إضافة حالة')),
                          TextFormField(
                              controller: total,
                              readOnly: true,
                              decoration:
                                  const InputDecoration(labelText: 'الإجمالي'),
                              validator: (_) =>
                                  selected.isEmpty ? 'اختر حالة' : null),
                          ListTile(
                              title: const Text('التاريخ والوقت'),
                              subtitle: Text(DateFormat('yyyy-MM-dd HH:mm')
                                  .format(created)),
                              onTap: () async {
                                final d = await chooseDateTime(c, created);
                                if (d != null) sd(() => created = d);
                              })
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            if (key.currentState!.validate())
                              Navigator.pop(c, true);
                          },
                          child: const Text('حفظ'))
                    ]))));
    if (ok == true) {
      await ClinicDatabase.instance.createInvoice(
          id,
          selected.map((x) => '${x['condition_name']}').join('، '),
          double.parse(total.text),
          selected,
          created);
      if (mounted) setState(load);
    }
    total.dispose();
  }

  Future<void> editInvoiceForPatient(Map<String, Object?> item) async {
    final desc = TextEditingController(text: '${item['description']}'),
        total = TextEditingController(text: '${item['total']}');
    DateTime created = DateTime.parse('${item['created_at']}');
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                    backgroundColor: card,
                    title: const Text('تعديل الفاتورة'),
                    content: Form(
                        key: key,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextFormField(
                              controller: desc,
                              decoration: const InputDecoration(
                                  labelText: 'الحالات / التفاصيل'),
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'مطلوب'
                                  : null),
                          TextFormField(
                              controller: total,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration:
                                  const InputDecoration(labelText: 'الإجمالي'),
                              validator: (v) => double.tryParse(v ?? '') == null
                                  ? 'مبلغ غير صحيح'
                                  : null),
                          ListTile(
                              title: const Text('التاريخ والوقت'),
                              subtitle: Text(DateFormat('yyyy-MM-dd HH:mm')
                                  .format(created)),
                              onTap: () async {
                                final d = await chooseDateTime(c, created);
                                if (d != null) sd(() => created = d);
                              })
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            if (key.currentState!.validate())
                              Navigator.pop(c, true);
                          },
                          child: const Text('حفظ'))
                    ]))));
    if (ok == true) {
      await ClinicDatabase.instance.updateInvoice(
          item['id'] as int, desc.text, double.parse(total.text), created);
      if (mounted) setState(load);
    }
    desc.dispose();
    total.dispose();
  }

  Future<void> addPaymentForPatient() async {
    final inv = await ClinicDatabase.instance.patientInvoices(id);
    if (!mounted) return;
    if (inv.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('أضف فاتورة أولاً')));
      return;
    }
    int invoiceId = inv.first['id'] as int;
    final amount = TextEditingController();
    final note = TextEditingController();
    DateTime paid = DateTime.now();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                    backgroundColor: card,
                    title: const Text('إضافة دفعة'),
                    content: Form(
                        key: key,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          DropdownButtonFormField<int>(
                              value: invoiceId,
                              decoration:
                                  const InputDecoration(labelText: 'الفاتورة'),
                              items: inv
                                  .map((x) => DropdownMenuItem(
                                      value: x['id'] as int,
                                      child: Text(
                                          'فاتورة #${x['id']} — ${x['total']}')))
                                  .toList(),
                              onChanged: (v) {
                                if (v != null) sd(() => invoiceId = v);
                              }),
                          TextFormField(
                              controller: amount,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration:
                                  const InputDecoration(labelText: 'المبلغ'),
                              validator: (v) => double.tryParse(v ?? '') == null
                                  ? 'مبلغ غير صحيح'
                                  : null),
                          TextField(
                              controller: note,
                              decoration:
                                  const InputDecoration(labelText: 'ملاحظات')),
                          ListTile(
                              title: const Text('التاريخ والوقت'),
                              subtitle: Text(
                                  DateFormat('yyyy-MM-dd HH:mm').format(paid)),
                              onTap: () async {
                                final d = await chooseDateTime(c, paid);
                                if (d != null) sd(() => paid = d);
                              })
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            if (key.currentState!.validate())
                              Navigator.pop(c, true);
                          },
                          child: const Text('حفظ'))
                    ]))));
    if (ok == true) {
      await ClinicDatabase.instance.addPayment(
          invoiceId, double.parse(amount.text), 'نقدي', note.text, paid);
      if (mounted) setState(load);
    }
    amount.dispose();
    note.dispose();
  }

  Future<void> editPaymentForPatient(Map<String, Object?> item) async {
    final amount = TextEditingController(text: '${item['amount']}'),
        note = TextEditingController(text: '${item['note']}');
    DateTime paid = DateTime.parse('${item['paid_at']}');
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                    backgroundColor: card,
                    title: const Text('تعديل الدفعة'),
                    content: Form(
                        key: key,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextFormField(
                              controller: amount,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                      decimal: true),
                              decoration:
                                  const InputDecoration(labelText: 'المبلغ'),
                              validator: (v) => double.tryParse(v ?? '') == null
                                  ? 'مبلغ غير صحيح'
                                  : null),
                          TextField(
                              controller: note,
                              decoration:
                                  const InputDecoration(labelText: 'ملاحظات')),
                          ListTile(
                              title: const Text('التاريخ والوقت'),
                              subtitle: Text(
                                  DateFormat('yyyy-MM-dd HH:mm').format(paid)),
                              onTap: () async {
                                final d = await chooseDateTime(c, paid);
                                if (d != null) sd(() => paid = d);
                              })
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            if (key.currentState!.validate())
                              Navigator.pop(c, true);
                          },
                          child: const Text('حفظ'))
                    ]))));
    if (ok == true) {
      await ClinicDatabase.instance.updatePayment(item['id'] as int,
          double.parse(amount.text), '${item['method']}', note.text, paid);
      if (mounted) setState(load);
    }
    amount.dispose();
    note.dispose();
  }

  Future<void> attachFile() async {
    final result = await FilePicker.platform
        .pickFiles(type: FileType.image, withData: false);
    if (result == null || result.files.single.path == null) return;
    final source = File(result.files.single.path!);
    final docs = await getApplicationDocumentsDirectory();
    final folder = Directory(p.join(docs.path, 'clinic_manager', 'Patients',
        'Patient_$id', 'Medical_Images'));
    await folder.create(recursive: true);
    final ext = p.extension(source.path);
    final target =
        p.join(folder.path, '${DateTime.now().millisecondsSinceEpoch}$ext');
    final copied = await source.copy(target);
    await ClinicDatabase.instance
        .addPatientFile(id, copied.path, p.basename(source.path), 'image');
    if (mounted) setState(load);
  }

  Widget sectionTitle(String title, IconData icon, {Widget? action}) => Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Row(children: [
        Icon(icon, color: gold),
        const SizedBox(width: 8),
        Expanded(
            child: Text(title,
                style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: gold))),
        if (action != null) action
      ]));
  String fmt(Object? value) {
    if (value == null) return '—';
    try {
      return DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse('$value'));
    } catch (_) {
      return '$value';
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
      textDirection: ui.TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: Text('${widget.patient['name']}')),
        body: ListView(padding: const EdgeInsets.all(14), children: [
          Card(
              color: card,
              child: ListTile(
                  leading: const Icon(Icons.person, color: gold),
                  title: Text('${widget.patient['name']}'),
                  subtitle: Text(
                      'الهاتف: ${widget.patient['phone']}\nرقم الملف: $id\nتاريخ التسجيل: ${fmt(widget.patient['created_at'])}'),
                  trailing: Wrap(children: [
                    IconButton(
                        onPressed: editPatient,
                        icon: const Icon(Icons.edit, color: gold)),
                    IconButton(
                        onPressed: deletePatientRecord,
                        icon: const Icon(Icons.delete, color: negative))
                  ]))),
          sectionTitle('الملاحظات الطبية', Icons.medical_information,
              action: FilledButton.icon(
                  onPressed: addNote,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة'))),
          FutureBuilder<List<Map<String, Object?>>>(
              future: notes,
              builder: (ctx, s) {
                final list = s.data ?? [];
                if (list.isEmpty) return const Text('لا توجد ملاحظات');
                return Column(
                    children: list
                        .map((n) => Card(
                            color: card,
                            child: ListTile(
                                title: Text('${n['note']}'),
                                subtitle: Text(
                                    '${fmt(n['created_at'])} • ${n['created_by']}'))))
                        .toList());
              }),
          sectionTitle('الصور الطبية', Icons.photo_library,
              action: FilledButton.icon(
                  onPressed: attachFile,
                  icon: const Icon(Icons.add_photo_alternate),
                  label: const Text('إرفاق صورة'))),
          FutureBuilder<List<Map<String, Object?>>>(
              future: files,
              builder: (ctx, s) {
                final list = s.data ?? [];
                if (list.isEmpty) return const Text('لا توجد صور مرفقة');
                return Column(
                    children: list.map((f) {
                  final path = '${f['file_path']}';
                  final file = File(path);
                  return Card(
                      color: card,
                      child: ListTile(
                          leading: file.existsSync()
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.file(file,
                                      width: 54, height: 54, fit: BoxFit.cover))
                              : const Icon(Icons.image, color: gold),
                          title: Text('${f['file_name']}'),
                          subtitle:
                              Text('تاريخ الإضافة: ${fmt(f['created_at'])}'),
                          trailing: IconButton(
                              onPressed: () async {
                                await ClinicDatabase.instance
                                    .deletePatientFile(f['id'] as int);
                                if (file.existsSync()) await file.delete();
                                if (mounted) setState(load);
                              },
                              icon:
                                  const Icon(Icons.delete, color: negative)),
                          onTap: file.existsSync()
                              ? () => showDialog(
                                  context: context,
                                  builder: (c) => Dialog(
                                      child: InteractiveViewer(
                                          child: Image.file(file,
                                              fit: BoxFit.contain))))
                              : null));
                }).toList());
              }),
          sectionTitle('المواعيد', Icons.calendar_month,
              action: FilledButton.icon(
                  onPressed: addAppointmentForPatient,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة'))),
          FutureBuilder<List<Map<String, Object?>>>(
            future: appointments,
            builder: (ctx, snap) {
              final list = snap.data ?? <Map<String, Object?>>[];
              if (list.isEmpty) return const Text('لا توجد مواعيد مسجلة');
              return Column(
                  children: list.map<Widget>((a) {
                return Card(
                    color: card,
                    child: ListTile(
                      title: Text(fmt(a['starts_at'])),
                      subtitle: Text('${a['status']} • ${a['phone']}'),
                      trailing: PopupMenuButton<String>(
                        onSelected: (value) async {
                          if (value == 'edit')
                            await editAppointmentForPatient(a);
                          if (value == 'delete') {
                            await ClinicDatabase.instance
                                .deleteAppointment(a['id'] as int);
                            if (mounted) setState(load);
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                              value: 'edit', child: Text('تعديل الموعد')),
                          PopupMenuItem(
                              value: 'delete', child: Text('حذف الموعد'))
                        ],
                      ),
                    ));
              }).toList());
            },
          ),
          sectionTitle('الفواتير والرصيد', Icons.receipt_long,
              action: FilledButton.icon(
                  onPressed: addInvoiceForPatient,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة'))),
          FutureBuilder<List<Map<String, Object?>>>(
            future: invoices,
            builder: (ctx, snap) {
              final list = snap.data ?? <Map<String, Object?>>[];
              if (list.isEmpty) return const Text('لا توجد فواتير');
              final total = list.fold<double>(
                  0, (sum, x) => sum + (x['total'] as num).toDouble());
              final paid = list.fold<double>(
                  0, (sum, x) => sum + (x['paid'] as num).toDouble());
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                        color: card,
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Text(
                                'إجمالي الفواتير: ${total.toStringAsFixed(2)} | المدفوع: ${paid.toStringAsFixed(2)} | المتبقي: ${(total - paid).toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold)))),
                    ...list.map<Widget>((x) => Card(
                        color: card,
                        child: ListTile(
                          title:
                              Text('فاتورة #${x['id']} — ${x['description']}'),
                          subtitle: Text(
                              '${fmt(x['created_at'])}\nالإجمالي: ${x['total']} • المدفوع: ${x['paid']} • المتبقي: ${((x['total'] as num) - (x['paid'] as num)).toStringAsFixed(2)}'),
                          isThreeLine: true,
                          trailing: PopupMenuButton<String>(
                            onSelected: (value) async {
                              if (value == 'edit')
                                await editInvoiceForPatient(x);
                              if (value == 'delete') {
                                await ClinicDatabase.instance
                                    .deleteInvoice(x['id'] as int);
                                if (mounted) setState(load);
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'edit', child: Text('تعديل الفاتورة')),
                              PopupMenuItem(
                                  value: 'delete', child: Text('حذف الفاتورة'))
                            ],
                          ),
                        ))),
                  ]);
            },
          ),
          sectionTitle('سجل الدفعات', Icons.payments,
              action: FilledButton.icon(
                  onPressed: addPaymentForPatient,
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة'))),
          FutureBuilder<List<Map<String, Object?>>>(
            future: payments,
            builder: (ctx, snap) {
              final list = snap.data ?? <Map<String, Object?>>[];
              if (list.isEmpty) return const Text('لا توجد دفعات مسجلة');
              return Column(
                  children: list
                      .map<Widget>((x) => Card(
                          color: card,
                          child: ListTile(
                            title: Text(
                                'دفعة ${x['amount']} — ${x['description']}'),
                            subtitle: Text(
                                '${fmt(x['paid_at'])} • ${x['method']} • ${x['note']}'),
                            trailing: PopupMenuButton<String>(
                              onSelected: (value) async {
                                if (value == 'edit')
                                  await editPaymentForPatient(x);
                                if (value == 'delete') {
                                  await ClinicDatabase.instance
                                      .deletePayment(x['id'] as int);
                                  if (mounted) setState(load);
                                }
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                    value: 'edit', child: Text('تعديل الدفعة')),
                                PopupMenuItem(
                                    value: 'delete', child: Text('حذف الدفعة'))
                              ],
                            ),
                          )))
                      .toList());
            },
          ),
        ]),
      ));
}

class AppointmentsPage extends StatefulWidget {
  final VoidCallback onChanged;
  const AppointmentsPage({super.key, required this.onChanged});
  @override
  State<AppointmentsPage> createState() => _AppointmentsPageState();
}

class _AppointmentsPageState extends State<AppointmentsPage> {
  DateTime date = DateTime.now();
  DateTime rangeTo = DateTime.now();
  bool rangeMode = false;
  String availability = 'all';
  Future<List<Map<String, Object?>>>? future;
  Future<Map<String, String>>? settingsFuture;
  @override
  void initState() {
    super.initState();
    load();
    clinicSettingsRevision.addListener(_settingsChanged);
  }

  void _settingsChanged() {
    if (mounted) setState(load);
  }

  @override
  void dispose() {
    clinicSettingsRevision.removeListener(_settingsChanged);
    super.dispose();
  }

  void load() {
    future = rangeMode
        ? ClinicDatabase.instance.appointmentsBetween(date, rangeTo)
        : ClinicDatabase.instance.appointmentsForDate(date);
    settingsFuture = ClinicDatabase.instance.getSettings();
  }

  String dayName(DateTime d) {
    const names = {
      DateTime.sunday: 'الأحد',
      DateTime.monday: 'الاثنين',
      DateTime.tuesday: 'الثلاثاء',
      DateTime.wednesday: 'الأربعاء',
      DateTime.thursday: 'الخميس',
      DateTime.friday: 'الجمعة',
      DateTime.saturday: 'السبت'
    };
    return names[d.weekday] ?? '';
  }

  TimeOfDay parseTime(String value) {
    final a = value.split(':');
    return TimeOfDay(
        hour: int.tryParse(a[0]) ?? 9,
        minute: int.tryParse(a.length > 1 ? a[1] : '0') ?? 0);
  }

  Future<void> chooseDate() async {
    final picked = await showDatePicker(
        context: context,
        initialDate: date,
        firstDate: DateTime(2000),
        lastDate: DateTime.now().add(const Duration(days: 1460)));
    if (picked != null)
      setState(() {
        date = picked;
        load();
      });
  }

  Future<void> chooseRange() async {
    final end = await showDatePicker(
        context: context,
        initialDate: rangeTo.isBefore(date) ? date : rangeTo,
        firstDate: date,
        lastDate: DateTime.now().add(const Duration(days: 1460)));
    if (end != null)
      setState(() {
        rangeTo = end;
        rangeMode = true;
        load();
      });
  }

  Future<void> editAppointment(Map<String, Object?> appointment) async {
    final patients = await ClinicDatabase.instance.searchPatients('');
    final name = TextEditingController(text: '${appointment['patient_name']}');
    final phone = TextEditingController(text: '${appointment['phone']}');
    final parsed = DateTime.parse('${appointment['starts_at']}');
    DateTime selectedDate = parsed;
    TimeOfDay selectedTime = TimeOfDay.fromDateTime(parsed);
    int? selectedPatient = appointment['patient_id'] as int?;
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                    backgroundColor: card,
                    title: const Text('تعديل الموعد'),
                    content: Form(
                        key: form,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              ListTile(
                                  title: Text(selectedPatient == null
                                      ? 'اختيار مريض مسجل'
                                      : 'المريض المختار: ${name.text}'),
                                  trailing: const Icon(Icons.search),
                                  onTap: () async {
                                    final picked = await showSearchablePicker(
                                        ctx,
                                        'اختيار المريض',
                                        patients,
                                        (p) => '${p['name']} — ${p['phone']}');
                                    if (picked != null) {
                                      sd(() {
                                        selectedPatient = picked['id'] as int;
                                        name.text = '${picked['name']}';
                                        phone.text = '${picked['phone']}';
                                      });
                                    }
                                  }),
                              TextFormField(
                                  controller: name,
                                  decoration: const InputDecoration(
                                      labelText: 'اسم المريض'),
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'أدخل الاسم'
                                          : null),
                              TextFormField(
                                  controller: phone,
                                  keyboardType: TextInputType.phone,
                                  decoration: const InputDecoration(
                                      labelText: 'رقم الهاتف'),
                                  onChanged: (v) async {
                                    final p = await ClinicDatabase.instance
                                        .findPatientByPhone(v);
                                    if (p != null)
                                      sd(() => name.text = '${p['name']}');
                                  },
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'أدخل الهاتف'
                                          : null),
                              ListTile(
                                  title: const Text('التاريخ'),
                                  subtitle: Text(DateFormat('yyyy-MM-dd')
                                      .format(selectedDate)),
                                  onTap: () async {
                                    final d = await showDatePicker(
                                        context: ctx,
                                        initialDate: selectedDate,
                                        firstDate: DateTime(2000),
                                        lastDate: DateTime.now()
                                            .add(const Duration(days: 1460)));
                                    if (d != null) sd(() => selectedDate = d);
                                  }),
                              ListTile(
                                  title: const Text('الوقت'),
                                  subtitle: Text(selectedTime.format(ctx)),
                                  onTap: () async {
                                    final t = await showTimePicker(
                                        context: ctx,
                                        initialTime: selectedTime);
                                    if (t != null) sd(() => selectedTime = t);
                                  }),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            if (form.currentState!.validate())
                              Navigator.pop(ctx, true);
                          },
                          child: const Text('حفظ'))
                    ]))));
    if (ok == true) {
      final dt = DateTime(selectedDate.year, selectedDate.month,
          selectedDate.day, selectedTime.hour, selectedTime.minute);
      try {
        await ClinicDatabase.instance.updateAppointment(
            appointment['id'] as int, name.text.trim(), phone.text.trim(), dt);
        if (mounted) setState(load);
        widget.onChanged();
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    name.dispose();
    phone.dispose();
  }

  Future<void> bookSlot(DateTime slot) async {
    final patients = await ClinicDatabase.instance.searchPatients('');
    final name = TextEditingController(), phone = TextEditingController();
    int? selectedPatient;
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                    backgroundColor: card,
                    title:
                        Text('حجز موعد — ${DateFormat('HH:mm').format(slot)}'),
                    content: Form(
                        key: form,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              ListTile(
                                  title: Text(selectedPatient == null
                                      ? 'اختيار المريض من القائمة'
                                      : 'المريض المختار: ${name.text}'),
                                  trailing: const Icon(Icons.search),
                                  onTap: () async {
                                    final picked = await showSearchablePicker(
                                        ctx,
                                        'اختيار المريض',
                                        patients,
                                        (p) => '${p['name']} — ${p['phone']}');
                                    if (picked != null) {
                                      sd(() {
                                        selectedPatient = picked['id'] as int;
                                        name.text = '${picked['name']}';
                                        phone.text = '${picked['phone']}';
                                      });
                                    }
                                  }),
                              const SizedBox(height: 8),
                              TextFormField(
                                  controller: name,
                                  decoration: const InputDecoration(
                                      labelText: 'اسم المريض'),
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'أدخل الاسم'
                                          : null),
                              const SizedBox(height: 8),
                              TextFormField(
                                  controller: phone,
                                  keyboardType: TextInputType.phone,
                                  decoration: const InputDecoration(
                                      labelText: 'رقم الهاتف'),
                                  onChanged: (v) async {
                                    final patient = await ClinicDatabase
                                        .instance
                                        .findPatientByPhone(v);
                                    if (patient != null)
                                      sd(() =>
                                          name.text = '${patient['name']}');
                                  },
                                  validator: (v) =>
                                      v == null || v.trim().isEmpty
                                          ? 'أدخل رقم الهاتف'
                                          : null),
                            ]))),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            if (form.currentState!.validate())
                              Navigator.pop(ctx, true);
                          },
                          child: const Text('تأكيد الحجز'))
                    ]))));
    if (ok == true) {
      try {
        await ClinicDatabase.instance
            .createAppointment(name.text.trim(), phone.text.trim(), slot);
        if (mounted) {
          setState(load);
          widget.onChanged();
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('تم حجز الموعد')));
        }
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    name.dispose();
    phone.dispose();
  }

  Future<void> bookedSlot(Map<String, Object?> appointment) async {
    await showDialog<void>(
        context: context,
        builder: (ctx) => Directionality(
            textDirection: ui.TextDirection.rtl,
            child: AlertDialog(
                backgroundColor: card,
                title: const Text('تفاصيل الموعد'),
                content: Text(
                    'المريض: ${appointment['patient_name']}\nالهاتف: ${appointment['phone']}\nالوقت: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse('${appointment['starts_at']}'))}\nالحالة: ${appointment['status']}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إغلاق')),
                  TextButton(
                      onPressed: () async {
                        Navigator.pop(ctx);
                        await editAppointment(appointment);
                      },
                      child: const Text('تعديل')),
                  TextButton(
                      onPressed: () async {
                        await ClinicDatabase.instance.setAppointmentStatus(
                            appointment['id'] as int, 'ملغي');
                        Navigator.pop(ctx);
                        if (mounted) setState(load);
                        widget.onChanged();
                      },
                      child: const Text('إلغاء الحجز',
                          style: TextStyle(color: negative))),
                ])));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, String>>(
      future: settingsFuture,
      builder: (ctx, ss) {
        if (!ss.hasData)
          return const Center(child: CircularProgressIndicator());
        final settings = ss.data!;
        if (rangeMode) {
          return Column(children: [
            Padding(
                padding: const EdgeInsets.all(12),
                child: Card(
                    color: card,
                    child: ListTile(
                        leading: const Icon(Icons.date_range, color: gold),
                        title: const Text('المواعيد بين تاريخين'),
                        subtitle: Text(
                            '${DateFormat('yyyy-MM-dd').format(date)} — ${DateFormat('yyyy-MM-dd').format(rangeTo)}'),
                        trailing: IconButton(
                            onPressed: chooseRange,
                            icon: const Icon(Icons.edit_calendar,
                                color: gold))))),
            Expanded(
                child: FutureBuilder<List<Map<String, Object?>>>(
                    future: future,
                    builder: (ctx, snap) {
                      if (snap.connectionState == ConnectionState.waiting)
                        return const Center(child: CircularProgressIndicator());
                      final items = snap.data ?? [];
                      if (items.isEmpty)
                        return const Center(
                            child: Text('لا توجد مواعيد ضمن النطاق المحدد'));
                      return ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final a = items[i];
                            return Card(
                                color: card,
                                child: ListTile(
                                    leading:
                                        const Icon(Icons.event, color: gold),
                                    title: Text('${a['patient_name']}'),
                                    subtitle: Text(
                                        '${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse('${a['starts_at']}'))} • ${a['phone']}'),
                                    trailing: IconButton(
                                        onPressed: () => bookedSlot(a),
                                        icon: const Icon(Icons.more_horiz))));
                          });
                    })),
          ]);
        }
        final duration =
            int.tryParse(settings['appointment_duration'] ?? '30') ?? 30;
        final start = parseTime(settings['work_start'] ?? '09:00');
        final end = parseTime(settings['work_end'] ?? '17:00');
        final days = (settings['work_days'] ?? '0,1,2,3,4,5,6')
            .split(',')
            .map((x) => int.tryParse(x) ?? -1)
            .toSet();
        final dayCode = date.weekday == DateTime.sunday ? 0 : date.weekday;
        final isWorkday = days.contains(dayCode);
        final startMinutes = start.hour * 60 + start.minute,
            endMinutes = end.hour * 60 + end.minute;
        final slots = <DateTime>[];
        if (isWorkday && duration > 0 && endMinutes > startMinutes) {
          for (int minute = startMinutes;
              minute + duration <= endMinutes;
              minute += duration) {
            slots.add(DateTime(
                date.year, date.month, date.day, minute ~/ 60, minute % 60));
          }
        }
        return Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Card(
                  color: card,
                  child: ListTile(
                      leading: const Icon(Icons.calendar_month, color: gold),
                      title: const Text('مواعيد اليوم'),
                      subtitle: Text(
                          '${dayName(date)} ${DateFormat('yyyy-MM-dd').format(date)}'),
                      trailing: IconButton(
                          onPressed: chooseDate,
                          icon: const Icon(Icons.edit_calendar, color: gold)),
                      onTap: chooseDate))),
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Wrap(spacing: 16, children: [
                InkWell(
                    onTap: () => setState(() {
                          availability =
                              availability == 'available' ? 'all' : 'available';
                        }),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                              color: positive,
                              borderRadius: BorderRadius.circular(5))),
                      const SizedBox(width: 5),
                      const Text('متاح')
                    ])),
                InkWell(
                    onTap: () => setState(() {
                          availability =
                              availability == 'booked' ? 'all' : 'booked';
                        }),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                              color: negative,
                              borderRadius: BorderRadius.circular(5))),
                      const SizedBox(width: 5),
                      const Text('محجوز')
                    ])),
                OutlinedButton.icon(
                    onPressed: chooseRange,
                    icon: const Icon(Icons.date_range),
                    label: Text(rangeMode
                        ? 'حتى ${DateFormat('yyyy-MM-dd').format(rangeTo)}'
                        : 'بين تاريخين')),
                if (rangeMode)
                  TextButton(
                      onPressed: () => setState(() {
                            rangeMode = false;
                            load();
                          }),
                      child: const Text('اليوم')),
                Text('مدة الموعد: $duration دقيقة',
                    style: const TextStyle(color: muted)),
              ])),
          Expanded(
              child: !isWorkday
                  ? const Center(
                      child:
                          Text('العيادة مغلقة في هذا اليوم حسب إعدادات الدوام'))
                  : slots.isEmpty
                      ? const Center(
                          child: Text('لا توجد فترات متاحة ضمن ساعات الدوام'))
                      : FutureBuilder<List<Map<String, Object?>>>(
                          future: future,
                          builder: (ctx, s) {
                            if (s.connectionState == ConnectionState.waiting)
                              return const Center(
                                  child: CircularProgressIndicator());
                            final booked = <String, Map<String, Object?>>{};
                            for (final a in (s.data ?? [])) {
                              final dt = DateTime.parse('${a['starts_at']}');
                              booked['${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}'] =
                                  a;
                            }
                            final visibleSlots = slots.where((slot) {
                              final key =
                                  '${slot.hour.toString().padLeft(2, '0')}:${slot.minute.toString().padLeft(2, '0')}';
                              final a = booked[key];
                              return availability == 'all' ||
                                  (availability == 'available' && a == null) ||
                                  (availability == 'booked' && a != null);
                            }).toList();
                            return GridView.builder(
                                padding: const EdgeInsets.all(12),
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                        maxCrossAxisExtent: 230,
                                        mainAxisExtent: 105,
                                        crossAxisSpacing: 10,
                                        mainAxisSpacing: 10),
                                itemCount: visibleSlots.length,
                                itemBuilder: (ctx, i) {
                                  final slot = visibleSlots[i];
                                  final key =
                                      '${slot.hour.toString().padLeft(2, '0')}:${slot.minute.toString().padLeft(2, '0')}';
                                  final a = booked[key];
                                  return InkWell(
                                      onTap: () => a == null
                                          ? bookSlot(slot)
                                          : bookedSlot(a),
                                      child: Container(
                                          decoration: BoxDecoration(
                                              color: a == null
                                                  ? positive
                                                  : negative,
                                              borderRadius:
                                                  BorderRadius.circular(12)),
                                          padding: const EdgeInsets.all(10),
                                          child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Text(key,
                                                    style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 18)),
                                                if (a != null) ...[
                                                  Text('${a['patient_name']}',
                                                      style: const TextStyle(
                                                          color: Colors.white),
                                                      maxLines: 1,
                                                      overflow: TextOverflow
                                                          .ellipsis),
                                                  Text('${a['phone']}',
                                                      style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 12)),
                                                ] else
                                                  const Text(
                                                      'متاح — اضغط للحجز',
                                                      style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 12)),
                                              ])));
                                });
                          })),
        ]);
      });
}

class FinancePage extends StatefulWidget {
  const FinancePage({super.key});
  @override
  State<FinancePage> createState() => _FinancePageState();
}

class _FinancePageState extends State<FinancePage> {
  Future<void> refresh() async {
    if (mounted) setState(() {});
  }

  Future<void> newInvoice() async {
    final patients = await ClinicDatabase.instance.searchPatients('');
    final conditions = await ClinicDatabase.instance.listMedicalConditions();
    if (!mounted) return;
    if (patients.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('أضف مريضاً أولاً')));
      return;
    }
    if (conditions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('أضف حالة مرضية أولاً من صفحة الحالات')));
      return;
    }
    int patientId = patients.first['id'] as int;
    final amount = TextEditingController(text: '0.00');
    final selected = <Map<String, Object?>>[];
    DateTime invoiceDate = DateTime.now();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
            builder: (ctx, sd) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                  backgroundColor: card,
                  title: const Text('فاتورة جديدة'),
                  content: Form(
                      key: key,
                      child: SingleChildScrollView(
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                        ListTile(
                            title: Text(
                                'المريض: ${patients.firstWhere((x) => x['id'] == patientId)['name']}'),
                            trailing: const Icon(Icons.search),
                            onTap: () async {
                              final v = await showSearchablePicker(
                                  ctx,
                                  'اختيار المريض',
                                  patients,
                                  (x) => '${x['name']} — ${x['phone']}');
                              if (v != null)
                                sd(() => patientId = v['id'] as int);
                            }),
                        const Divider(),
                        ...selected.asMap().entries.map((entry) {
                          final i = entry.key;
                          final item = entry.value;
                          return ListTile(
                              title: Text('${item['condition_name']}'),
                              subtitle: Text('السعر: ${item['price']}'),
                              trailing: IconButton(
                                  icon: const Icon(Icons.remove_circle,
                                      color: negative),
                                  onPressed: () {
                                    sd(() {
                                      selected.removeAt(i);
                                      amount.text = selected
                                          .fold<double>(
                                              0,
                                              (v, x) =>
                                                  v +
                                                  (x['price'] as num)
                                                      .toDouble())
                                          .toStringAsFixed(2);
                                    });
                                  }));
                        }),
                        OutlinedButton.icon(
                            onPressed: () async {
                              final v = await showSearchablePicker(
                                  ctx,
                                  'اختيار الحالة المرضية',
                                  conditions,
                                  (x) => '${x['name']} — ${x['price']}');
                              if (v != null)
                                sd(() {
                                  selected.add({
                                    'condition_id': v['id'],
                                    'condition_name': v['name'],
                                    'price': v['price']
                                  });
                                  amount.text = selected
                                      .fold<double>(
                                          0,
                                          (sum, x) =>
                                              sum +
                                              (x['price'] as num).toDouble())
                                      .toStringAsFixed(2);
                                });
                            },
                            icon: const Icon(Icons.add),
                            label: const Text('إضافة حالة مرضية')),
                        TextFormField(
                            controller: amount,
                            readOnly: true,
                            decoration:
                                const InputDecoration(labelText: 'الإجمالي'),
                            validator: (_) => selected.isEmpty
                                ? 'اختر حالة مرضية واحدة على الأقل'
                                : null),
                        ListTile(
                            title: const Text('تاريخ ووقت الفاتورة'),
                            subtitle: Text(DateFormat('yyyy-MM-dd HH:mm')
                                .format(invoiceDate)),
                            onTap: () async {
                              final d = await chooseDateTime(ctx, invoiceDate);
                              if (d != null) sd(() => invoiceDate = d);
                            }),
                      ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          if (key.currentState!.validate())
                            Navigator.pop(ctx, true);
                        },
                        child: const Text('حفظ'))
                  ],
                ))));
    if (ok == true) {
      final description =
          selected.map((x) => '${x['condition_name']}').join('، ');
      await ClinicDatabase.instance.createInvoice(patientId, description,
          double.parse(amount.text), selected, invoiceDate);
      if (mounted) {
        refresh();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تم إنشاء الفاتورة')));
      }
    }
    amount.dispose();
  }

  Future<void> newExpense() async {
    final title = TextEditingController(),
        amount = TextEditingController(),
        note = TextEditingController();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
            textDirection: ui.TextDirection.rtl,
            child: AlertDialog(
                backgroundColor: card,
                title: const Text('تسجيل مصروف'),
                content: Form(
                    key: key,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextFormField(
                          controller: title,
                          decoration:
                              const InputDecoration(labelText: 'بيان المصروف'),
                          validator: (v) => v == null || v.trim().isEmpty
                              ? 'أدخل البيان'
                              : null),
                      const SizedBox(height: 8),
                      TextFormField(
                          controller: amount,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'المبلغ'),
                          validator: (v) => double.tryParse(v ?? '') == null
                              ? 'أدخل مبلغاً صحيحاً'
                              : null),
                      const SizedBox(height: 8),
                      TextField(
                          controller: note,
                          decoration:
                              const InputDecoration(labelText: 'ملاحظات')),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        if (key.currentState!.validate())
                          Navigator.pop(ctx, true);
                      },
                      child: const Text('حفظ'))
                ])));
    if (ok == true) {
      await ClinicDatabase.instance.addExpense(title.text.trim(),
          double.parse(amount.text), note.text.trim(), DateTime.now());
      refresh();
    }
    title.dispose();
    amount.dispose();
    note.dispose();
  }

  Future<void> editInvoice(Map<String, Object?> item) async {
    final description = TextEditingController(text: '${item['description']}');
    final total = TextEditingController(text: '${item['total']}');
    DateTime when = DateTime.parse('${item['created_at']}');
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, sd) => AlertDialog(
                  backgroundColor: card,
                  title: const Text('تعديل الفاتورة'),
                  content: Form(
                      key: key,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        TextFormField(
                            controller: description,
                            decoration:
                                const InputDecoration(labelText: 'التفاصيل'),
                            validator: (v) =>
                                v == null || v.trim().isEmpty ? 'مطلوب' : null),
                        TextFormField(
                            controller: total,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration:
                                const InputDecoration(labelText: 'الإجمالي'),
                            validator: (v) => double.tryParse(v ?? '') == null
                                ? 'مبلغ غير صحيح'
                                : null),
                        ListTile(
                            title: const Text('التاريخ والوقت'),
                            subtitle: Text(
                                DateFormat('yyyy-MM-dd HH:mm').format(when)),
                            onTap: () async {
                              final d = await chooseDateTime(c, when);
                              if (d != null) sd(() => when = d);
                            }),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          if (key.currentState!.validate())
                            Navigator.pop(c, true);
                        },
                        child: const Text('حفظ'))
                  ],
                )));
    if (ok == true) {
      await ClinicDatabase.instance.updateInvoice(
          item['id'] as int, description.text, double.parse(total.text), when);
      refresh();
    }
    description.dispose();
    total.dispose();
  }

  Future<void> editExpense(Map<String, Object?> item) async {
    final title = TextEditingController(text: '${item['title']}');
    final amount = TextEditingController(text: '${item['amount']}');
    final note = TextEditingController(text: '${item['note'] ?? ''}');
    DateTime when = DateTime.parse('${item['spent_at']}');
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, sd) => AlertDialog(
                  backgroundColor: card,
                  title: const Text('تعديل المصروف'),
                  content: Form(
                      key: key,
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        TextFormField(
                            controller: title,
                            decoration:
                                const InputDecoration(labelText: 'البيان'),
                            validator: (v) =>
                                v == null || v.trim().isEmpty ? 'مطلوب' : null),
                        TextFormField(
                            controller: amount,
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration:
                                const InputDecoration(labelText: 'المبلغ'),
                            validator: (v) => double.tryParse(v ?? '') == null
                                ? 'مبلغ غير صحيح'
                                : null),
                        TextField(
                            controller: note,
                            decoration:
                                const InputDecoration(labelText: 'ملاحظات')),
                        ListTile(
                            title: const Text('التاريخ والوقت'),
                            subtitle: Text(
                                DateFormat('yyyy-MM-dd HH:mm').format(when)),
                            onTap: () async {
                              final d = await chooseDateTime(c, when);
                              if (d != null) sd(() => when = d);
                            }),
                      ])),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () {
                          if (key.currentState!.validate())
                            Navigator.pop(c, true);
                        },
                        child: const Text('حفظ'))
                  ],
                )));
    if (ok == true) {
      await ClinicDatabase.instance.updateExpense(item['id'] as int, title.text,
          double.parse(amount.text), note.text, when);
      refresh();
    }
    title.dispose();
    amount.dispose();
    note.dispose();
  }

  Future<void> addPayment(Map<String, Object?> invoice) async {
    final amount = TextEditingController(), note = TextEditingController();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
            textDirection: ui.TextDirection.rtl,
            child: AlertDialog(
                backgroundColor: card,
                title: Text('دفعة للفاتورة رقم ${invoice['id']}'),
                content: Form(
                    key: key,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextFormField(
                          controller: amount,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'مبلغ الدفعة'),
                          validator: (v) => double.tryParse(v ?? '') == null
                              ? 'أدخل مبلغاً صحيحاً'
                              : null),
                      const SizedBox(height: 8),
                      TextField(
                          controller: note,
                          decoration:
                              const InputDecoration(labelText: 'ملاحظات')),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        if (key.currentState!.validate())
                          Navigator.pop(ctx, true);
                      },
                      child: const Text('تسجيل'))
                ])));
    if (ok == true) {
      await ClinicDatabase.instance.addPayment(invoice['id'] as int,
          double.parse(amount.text), 'نقدي', note.text.trim());
      refresh();
    }
    amount.dispose();
    note.dispose();
  }

  Future<void> printInvoice(Map<String, Object?> inv) async {
    final total = (inv['total'] as num).toDouble(),
        paid = (inv['paid'] as num).toDouble();
    final doc = pw.Document();
    doc.addPage(pw.Page(
        build: (ctx) => pw.Directionality(
            textDirection: pw.TextDirection.rtl,
            child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('فاتورة علاج',
                      style: pw.TextStyle(
                          fontSize: 24, fontWeight: pw.FontWeight.bold)),
                  pw.SizedBox(height: 20),
                  pw.Text('رقم الفاتورة: ${inv['id']}'),
                  pw.Text('اسم المريض: ${inv['patient_name']}'),
                  pw.Text('الهاتف: ${inv['patient_phone']}'),
                  pw.Text('التاريخ: ${inv['created_at']}'),
                  pw.Divider(),
                  pw.Text('تفاصيل العلاج: ${inv['description']}'),
                  pw.SizedBox(height: 20),
                  pw.Text('الإجمالي: ${total.toStringAsFixed(2)}'),
                  pw.Text('المدفوع: ${paid.toStringAsFixed(2)}'),
                  pw.Text('المتبقي: ${(total - paid).toStringAsFixed(2)}'),
                  pw.SizedBox(height: 30),
                  pw.Text('شكراً لزيارتكم'),
                ]))));
    await Printing.layoutPdf(onLayout: (_) => doc.save());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<
          List<Map<String, Object?>>>(
      future: ClinicDatabase.instance.financeInvoices(),
      builder: (ctx, s) {
        final invoices = s.data ?? [];
        return ListView(padding: const EdgeInsets.all(12), children: [
          FutureBuilder<Map<String, double>>(
              future: ClinicDatabase.instance.financeTotals(),
              builder: (ctx, t) {
                final v = t.data ?? {};
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  StatCard(
                      title: 'المدخولات',
                      value: (v['income'] ?? 0).toStringAsFixed(2),
                      icon: Icons.payments),
                  StatCard(
                      title: 'المصروفات',
                      value: (v['expenses'] ?? 0).toStringAsFixed(2),
                      icon: Icons.money_off),
                  StatCard(
                      title: 'الصافي',
                      value: (v['profit'] ?? 0).toStringAsFixed(2),
                      icon: Icons.trending_up),
                  StatCard(
                      title: 'المتبقيات',
                      value: (v['due'] ?? 0).toStringAsFixed(2),
                      icon: Icons.account_balance_wallet),
                ]);
              }),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: primary),
                onPressed: newInvoice,
                icon: const Icon(Icons.add),
                label: const Text('فاتورة جديدة')),
            OutlinedButton.icon(
                onPressed: newExpense,
                icon: const Icon(Icons.money_off),
                label: const Text('إضافة مصروف')),
          ]),
          const SizedBox(height: 16),
          const Text('فواتير المرضى',
              style: TextStyle(fontSize: 20, color: gold)),
          if (invoices.isEmpty)
            const Padding(
                padding: EdgeInsets.all(20), child: Text('لا توجد فواتير بعد')),
          ...invoices.map((inv) {
            final total = (inv['total'] as num).toDouble(),
                paid = (inv['paid'] as num).toDouble();
            return Card(
                color: card,
                child: ListTile(
                    title:
                        Text('فاتورة #${inv['id']} — ${inv['patient_name']}'),
                    subtitle: Text(
                        '${inv['description']}\\nالإجمالي: ${total.toStringAsFixed(2)} • المدفوع: ${paid.toStringAsFixed(2)} • المتبقي: ${(total - paid).toStringAsFixed(2)}'),
                    isThreeLine: true,
                    trailing: PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'pay') addPayment(inv);
                          if (v == 'pdf') printInvoice(inv);
                          if (v == 'delete') {
                            ClinicDatabase.instance
                                .deleteInvoice(inv['id'] as int)
                                .then((_) => refresh());
                          }
                        },
                        itemBuilder: (_) => const [
                              PopupMenuItem(
                                  value: 'pay', child: Text('تسجيل دفعة')),
                              PopupMenuItem(
                                  value: 'pdf', child: Text('طباعة PDF')),
                              PopupMenuItem(
                                  value: 'delete', child: Text('حذف الفاتورة'))
                            ])));
          }),
          const SizedBox(height: 14),
          const Text('المصروفات', style: TextStyle(fontSize: 20, color: gold)),
          FutureBuilder<List<Map<String, Object?>>>(
              future: ClinicDatabase.instance.financeExpenses(),
              builder: (ctx, e) {
                final list = e.data ?? [];
                if (list.isEmpty)
                  return const Padding(
                      padding: EdgeInsets.all(12),
                      child: Text('لا توجد مصروفات مسجلة'));
                return Column(
                    children: list
                        .map((x) => Card(
                            color: card,
                            child: ListTile(
                                title: Text('${x['title']}'),
                                subtitle:
                                    Text('${x['spent_at']} • ${x['note']}'),
                                trailing: Wrap(children: [
                                  Text(
                                      '${(x['amount'] as num).toStringAsFixed(2)}'),
                                  IconButton(
                                      onPressed: () => editExpense(x),
                                      icon:
                                          const Icon(Icons.edit, color: gold)),
                                  IconButton(
                                      onPressed: () async {
                                        await ClinicDatabase.instance
                                            .deleteExpense(x['id'] as int);
                                        refresh();
                                      },
                                      icon: const Icon(Icons.delete,
                                          color: negative))
                                ]))))
                        .toList());
              }),
          const SizedBox(height: 12),
          const Text(
              'الأرقام بعملة افتراضية؛ يمكن تحديد العملة في إعدادات لاحقة.',
              style: TextStyle(color: muted, fontSize: 12)),
        ]);
      });
}

class MedicalConditionsPage extends StatefulWidget {
  const MedicalConditionsPage({super.key});
  @override
  State<MedicalConditionsPage> createState() => _MedicalConditionsPageState();
}

class _MedicalConditionsPageState extends State<MedicalConditionsPage> {
  final search = TextEditingController();
  Future<List<Map<String, Object?>>> list() =>
      ClinicDatabase.instance.listMedicalConditions();
  Future<void> edit([Map<String, Object?>? item]) async {
    final name = TextEditingController(text: '${item?['name'] ?? ''}');
    final desc = TextEditingController(text: '${item?['description'] ?? ''}');
    final price = TextEditingController(text: '${item?['price'] ?? ''}');
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => Directionality(
              textDirection: ui.TextDirection.rtl,
              child: AlertDialog(
                backgroundColor: card,
                title: Text(
                    item == null ? 'إضافة حالة مرضية' : 'تعديل حالة مرضية'),
                content: Form(
                    key: key,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      TextFormField(
                          controller: name,
                          decoration:
                              const InputDecoration(labelText: 'اسم الحالة'),
                          validator: (v) =>
                              v == null || v.trim().isEmpty ? 'مطلوب' : null),
                      TextFormField(
                          controller: desc,
                          decoration: const InputDecoration(labelText: 'الوصف'),
                          maxLines: 3),
                      TextFormField(
                          controller: price,
                          decoration: const InputDecoration(labelText: 'السعر'),
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          validator: (v) => double.tryParse(v ?? '') == null
                              ? 'أدخل سعراً صحيحاً'
                              : null),
                    ])),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () {
                        if (key.currentState!.validate())
                          Navigator.pop(c, true);
                      },
                      child: const Text('حفظ'))
                ],
              ),
            ));
    if (ok == true) {
      try {
        if (item == null)
          await ClinicDatabase.instance.addMedicalCondition(
              name.text, desc.text, double.parse(price.text));
        else
          await ClinicDatabase.instance.updateMedicalCondition(
              item['id'] as int,
              name.text,
              desc.text,
              double.parse(price.text));
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    name.dispose();
    desc.dispose();
    price.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<
          List<Map<String, Object?>>>(
      future: list(),
      builder: (c, s) => ListView(padding: const EdgeInsets.all(14), children: [
            TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'بحث عام في الحالات')),
            Row(children: [
              const Expanded(
                  child: Text('الحالات المرضية',
                      style: TextStyle(
                          fontSize: 24, fontWeight: FontWeight.bold))),
              FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة'))
            ]),
            const SizedBox(height: 12),
            ...(s.data ?? [])
                .where((x) => '${x['name']} ${x['description']}'
                    .toLowerCase()
                    .contains(search.text.toLowerCase()))
                .map((x) => Card(
                    color: card,
                    child: ListTile(
                        title: Text('${x['name']}'),
                        subtitle:
                            Text('${x['description']}\nالسعر: ${x['price']}'),
                        isThreeLine: true,
                        trailing: Wrap(children: [
                          IconButton(
                              onPressed: () => edit(x),
                              icon: const Icon(Icons.edit, color: gold)),
                          IconButton(
                              onPressed: () async {
                                await ClinicDatabase.instance
                                    .deleteMedicalCondition(x['id'] as int);
                                if (mounted) setState(() {});
                              },
                              icon:
                                  const Icon(Icons.delete, color: negative)),
                        ]))))
          ]));
}

class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});
  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  final search = TextEditingController();
  Future<void> edit([Map<String, Object?>? item]) async {
    final name = TextEditingController(text: '${item?['name'] ?? ''}');
    final amount =
        TextEditingController(text: '${item?['default_amount'] ?? ''}');
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => Directionality(
            textDirection: ui.TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: card,
              title: Text(
                  item == null ? 'إضافة مصروف محفوظ' : 'تعديل مصروف محفوظ'),
              content: Form(
                  key: key,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextFormField(
                        controller: name,
                        decoration:
                            const InputDecoration(labelText: 'اسم المصروف'),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'أدخل اسم المصروف'
                            : null),
                    TextFormField(
                        controller: amount,
                        decoration: const InputDecoration(
                            labelText: 'التكلفة الافتراضية'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        validator: (v) => double.tryParse(v ?? '') == null
                            ? 'أدخل تكلفة صحيحة'
                            : null),
                  ])),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('إلغاء')),
                FilledButton(
                    onPressed: () {
                      if (key.currentState!.validate()) Navigator.pop(c, true);
                    },
                    child: const Text('حفظ'))
              ],
            )));
    if (ok == true) {
      try {
        if (item == null)
          await ClinicDatabase.instance
              .addExpenseCategory(name.text, double.parse(amount.text));
        else
          await ClinicDatabase.instance.updateExpenseCategory(
              item['id'] as int, name.text, double.parse(amount.text));
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
    name.dispose();
    amount.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<
          List<Map<String, Object?>>>(
      future: ClinicDatabase.instance.listExpenseCategories(),
      builder: (c, s) => ListView(padding: const EdgeInsets.all(14), children: [
            TextField(
                controller: search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    labelText: 'بحث عام في المصروفات')),
            Row(children: [
              const Expanded(
                  child: Text('المصروفات المحفوظة',
                      style: TextStyle(
                          fontSize: 24, fontWeight: FontWeight.bold))),
              FilledButton.icon(
                  onPressed: () => edit(),
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة'))
            ]),
            const SizedBox(height: 8),
            const Text(
                'أضف اسم المصروف وتكلفته هنا. عند تسجيل مصروف من الصفحة الرئيسية ستظهر هذه القائمة وتُعبّأ التكلفة تلقائياً مع إمكانية تعديلها.',
                style: TextStyle(color: muted)),
            const SizedBox(height: 12),
            ...(s.data ?? [])
                .where((x) => '${x['name']}'
                    .toLowerCase()
                    .contains(search.text.toLowerCase()))
                .map((x) => Card(
                    color: card,
                    child: ListTile(
                        title: Text('${x['name']}'),
                        subtitle: Text('التكلفة: ${x['default_amount'] ?? 0}'),
                        trailing: Wrap(children: [
                          IconButton(
                              onPressed: () => edit(x),
                              icon: const Icon(Icons.edit, color: gold)),
                          IconButton(
                              onPressed: () async {
                                await ClinicDatabase.instance
                                    .deleteExpenseCategory(x['id'] as int);
                                if (mounted) setState(() {});
                              },
                              icon:
                                  const Icon(Icons.delete, color: negative)),
                        ]))))
          ]));
}

class SettingsPage extends StatefulWidget {
  final bool isAdmin;
  const SettingsPage({super.key, required this.isAdmin});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final clinic = TextEditingController(),
      currency = TextEditingController(),
      duration = TextEditingController();
  bool loading = true;
  TimeOfDay workStart = const TimeOfDay(hour: 9, minute: 0),
      workEnd = const TimeOfDay(hour: 17, minute: 0);
  Set<int> workDays = {0, 1, 2, 3, 4, 5, 6};
  String currentDbPath = '';
  static const dayLabels = {
    0: 'الأحد',
    1: 'الاثنين',
    2: 'الثلاثاء',
    3: 'الأربعاء',
    4: 'الخميس',
    5: 'الجمعة',
    6: 'السبت'
  };
  String timeString(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  TimeOfDay readTime(String? s, TimeOfDay fallback) {
    if (s == null) return fallback;
    final a = s.split(':');
    return TimeOfDay(
        hour: int.tryParse(a[0]) ?? fallback.hour,
        minute: int.tryParse(a.length > 1 ? a[1] : '0') ?? fallback.minute);
  }

  Future<void> load() async {
    final v = await ClinicDatabase.instance.getSettings();
    clinic.text = v['clinic_name'] ?? 'إدارة العيادة';
    currency.text = v['currency'] ?? 'د.أ';
    duration.text = v['appointment_duration'] ?? '30';
    workStart = readTime(v['work_start'], workStart);
    workEnd = readTime(v['work_end'], workEnd);
    workDays = (v['work_days'] ?? '0,1,2,3,4,5,6')
        .split(',')
        .map((x) => int.tryParse(x) ?? -1)
        .where((x) => x >= 0 && x <= 6)
        .toSet();
    currentDbPath = ClinicDatabase.instance.databasePath;
    if (mounted) setState(() => loading = false);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    clinic.dispose();
    currency.dispose();
    duration.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final minutes = int.tryParse(duration.text.trim());
    if (minutes == null || minutes < 5 || minutes > 240) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('مدة الموعد يجب أن تكون بين 5 و240 دقيقة')));
      return;
    }
    if (workEnd.hour * 60 + workEnd.minute <=
        workStart.hour * 60 + workStart.minute) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('وقت نهاية الدوام يجب أن يكون بعد بدايته')));
      return;
    }
    await ClinicDatabase.instance
        .saveSetting('clinic_name', clinic.text.trim());
    await ClinicDatabase.instance.saveSetting('currency', currency.text.trim());
    await ClinicDatabase.instance
        .saveSetting('theme_style', clinicThemeStyle.value);
    await ClinicDatabase.instance
        .saveSetting('appointment_duration', '$minutes');
    await ClinicDatabase.instance
        .saveSetting('work_start', timeString(workStart));
    await ClinicDatabase.instance.saveSetting('work_end', timeString(workEnd));
    await ClinicDatabase.instance
        .saveSetting('work_days', (workDays.toList()..sort()).join(','));
    clinicSettingsRevision.value++;
    if (mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('تم حفظ الإعدادات')));
  }

  Future<void> pickTime(bool isStart) async {
    final picked = await showTimePicker(
        context: context, initialTime: isStart ? workStart : workEnd);
    if (picked != null)
      setState(() {
        if (isStart) {
          workStart = picked;
        } else {
          workEnd = picked;
        }
      });
  }

  Future<void> copyDirectory(Directory source, Directory target) async {
    if (!await source.exists()) return;
    await target.create(recursive: true);
    await for (final entity
        in source.list(recursive: false, followLinks: false)) {
      final destination = p.join(target.path, p.basename(entity.path));
      if (entity is Directory) {
        await copyDirectory(entity, Directory(destination));
      } else if (entity is File) {
        await entity.copy(destination);
      }
    }
  }

  Future<void> backup() async {
    final directory = await FilePicker.platform
        .getDirectoryPath(dialogTitle: 'اختر مجلد حفظ النسخة الاحتياطية');
    if (directory == null) return;
    try {
      await ClinicDatabase.instance.db.rawQuery('PRAGMA wal_checkpoint(FULL)');
      final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final backupFolder = Directory(p.join(directory, 'clinic_backup_$stamp'));
      await backupFolder.create(recursive: true);
      final dbFile = File(ClinicDatabase.instance.databasePath);
      final target = File(p.join(backupFolder.path, 'clinic.db'));
      await dbFile.copy(target.path);
      final docs = await getApplicationDocumentsDirectory();
      final images = Directory(p.join(docs.path, 'clinic_manager', 'Patients'));
      if (await images.exists()) {
        if (p.isWithin(
            p.normalize(images.path), p.normalize(backupFolder.path))) {
          throw Exception(
              'اختر مجلداً للنسخة الاحتياطية خارج مجلد صور المرضى.');
        }
        await copyDirectory(
            images, Directory(p.join(backupFolder.path, 'Patients')));
      }
      if (mounted)
        showDialog(
            context: context,
            builder: (c) => AlertDialog(
                    backgroundColor: card,
                    title: const Text('تم إنشاء النسخة الاحتياطية'),
                    content: SelectableText(
                        'تم حفظ قاعدة البيانات وملفات صور المرضى في:\n${backupFolder.path}'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('حسناً'))
                    ]));
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذر إنشاء النسخة: $e')));
    }
  }

  Future<void> restore() async {
    final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom, allowedExtensions: ['db'], withData: false);
    if (picked == null || picked.files.single.path == null) return;
    final confirm = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                backgroundColor: card,
                title: const Text('تأكيد الاستعادة'),
                content: const Text(
                    'سيتم استبدال قاعدة البيانات الحالية بالنسخة المختارة. تأكد من الاحتفاظ بنسخة حالية.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('استعادة'))
                ]));
    if (confirm != true) return;
    try {
      final destination = File(ClinicDatabase.instance.databasePath);
      await ClinicDatabase.instance.close();
      await File(picked.files.single.path!).copy(destination.path);
      final selectedDb = File(picked.files.single.path!);
      final backupImages =
          Directory(p.join(selectedDb.parent.path, 'Patients'));
      if (await backupImages.exists()) {
        final docs = await getApplicationDocumentsDirectory();
        await copyDirectory(backupImages,
            Directory(p.join(docs.path, 'clinic_manager', 'Patients')));
      }
      await ClinicDatabase.instance.initialize();
      if (mounted) {
        await load();
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('تمت الاستعادة بنجاح')));
      }
    } catch (e) {
      try {
        await ClinicDatabase.instance.initialize();
      } catch (_) {}
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذرت الاستعادة: $e')));
    }
  }

  Future<void> chooseDatabaseLocation() async {
    final directory = await FilePicker.platform
        .getDirectoryPath(dialogTitle: 'اختر مجلد حفظ قاعدة بيانات العيادة');
    if (directory == null) return;
    final target = File(p.join(directory, 'clinic.db'));
    if (await target.exists()) {
      final targetResolved = await target.resolveSymbolicLinks();
      final currentResolved = await File(ClinicDatabase.instance.databasePath)
          .resolveSymbolicLinks();
      final same = targetResolved == currentResolved;
      if (!same) {
        final replace = await showDialog<bool>(
            context: context,
            builder: (c) => AlertDialog(
                    backgroundColor: card,
                    title: const Text('قاعدة بيانات موجودة'),
                    content: const Text(
                        'يوجد ملف clinic.db في المجلد المختار. هل تريد استبداله بنسخة قاعدة بيانات العيادة الحالية؟'),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('استبدال'))
                    ]));
        if (replace != true) return;
      }
    }
    try {
      await ClinicDatabase.instance.changeDatabaseLocation(directory);
      if (mounted) {
        setState(() => currentDbPath = ClinicDatabase.instance.databasePath);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم نقل قاعدة البيانات وتحديث مسارها')));
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('تعذر نقل قاعدة البيانات: $e')));
    }
  }

  Future<void> toggleTheme(bool value) async {
    clinicDarkMode.value = value;
    await ClinicDatabase.instance
        .saveSetting('dark_mode', value ? 'true' : 'false');
    if (mounted) setState(() {});
  }

  Future<void> addUser() async {
    final u = TextEditingController(),
        name = TextEditingController(),
        pass = TextEditingController();
    String role = 'سكرتير';
    final form = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
        context: context,
        builder: (c) => StatefulBuilder(
            builder: (c, setD) => Directionality(
                textDirection: ui.TextDirection.rtl,
                child: AlertDialog(
                    backgroundColor: card,
                    title: const Text('إضافة مستخدم'),
                    content: Form(
                        key: form,
                        child:
                            Column(mainAxisSize: MainAxisSize.min, children: [
                          TextFormField(
                              controller: u,
                              decoration: const InputDecoration(
                                  labelText: 'اسم المستخدم'),
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'مطلوب'
                                  : null),
                          TextFormField(
                              controller: name,
                              decoration: const InputDecoration(
                                  labelText: 'الاسم الظاهر'),
                              validator: (v) => v == null || v.trim().isEmpty
                                  ? 'مطلوب'
                                  : null),
                          TextFormField(
                              controller: pass,
                              obscureText: true,
                              decoration: const InputDecoration(
                                  labelText: 'كلمة المرور (8 أحرف على الأقل)'),
                              validator: (v) => v == null || v.length < 8
                                  ? '8 أحرف على الأقل'
                                  : null),
                          DropdownButtonFormField<String>(
                              value: role,
                              decoration:
                                  const InputDecoration(labelText: 'الصلاحية'),
                              items: const [
                                DropdownMenuItem(
                                    value: 'سكرتير', child: Text('سكرتير')),
                                DropdownMenuItem(
                                    value: 'مدير / طبيب',
                                    child: Text('مدير / طبيب'))
                              ],
                              onChanged: (v) =>
                                  setD(() => role = v ?? 'سكرتير'))
                        ])),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text('إلغاء')),
                      FilledButton(
                          onPressed: () {
                            if (form.currentState!.validate())
                              Navigator.pop(c, true);
                          },
                          child: const Text('حفظ'))
                    ]))));
    if (ok == true) {
      try {
        await ClinicDatabase.instance
            .addUser(u.text, pass.text, role, name.text);
        if (mounted) setState(() {});
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('تعذر إضافة المستخدم: $e')));
      }
    }
    u.dispose();
    name.dispose();
    pass.dispose();
  }

  @override
  Widget build(BuildContext context) => loading
      ? const Center(child: CircularProgressIndicator())
      : ListView(padding: const EdgeInsets.all(16), children: [
          const Text('إعدادات العيادة',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Card(
              color: card,
              child: ListTile(
                  title: const Text('التنسيق العام'),
                  subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        DropdownButton<String>(
                            isExpanded: true,
                            value: clinicThemeStyle.value,
                            items: const [
                              DropdownMenuItem(
                                  value: 'main', child: Text('رئيسي')),
                              DropdownMenuItem(
                                  value: 'classic', child: Text('نهدي مع الأسود')),
                              DropdownMenuItem(
                                  value: 'green', child: Text('ذهبي مع أخضر')),
                              DropdownMenuItem(
                                  value: 'blue', child: Text('أبيض مع أزرق')),
                              DropdownMenuItem(
                                  value: 'pink', child: Text('زهري نسائي'))
                            ],
                            onChanged: (v) {
                              if (v != null)
                                setState(() {
                                  clinicThemeStyle.value = v;
                                });
                            })
                      ]))),
          Card(
              color: card,
              child: SwitchListTile(
                  title: const Text('الوضع الليلي'),
                  subtitle: Text(clinicDarkMode.value ? 'مفعّل' : 'معطّل'),
                  secondary: Icon(
                      clinicDarkMode.value ? Icons.dark_mode : Icons.light_mode,
                      color: gold),
                  value: clinicDarkMode.value,
                  onChanged: toggleTheme)),
          if (widget.isAdmin) ...[
            TextField(
                controller: clinic,
                decoration: const InputDecoration(labelText: 'اسم العيادة')),
            const SizedBox(height: 10),
            TextField(
                controller: currency,
                decoration: const InputDecoration(
                    labelText: 'رمز العملة (مثال: د.أ أو \$)')),
            const Divider(height: 30),
            const Text('جدول الدوام والمواعيد',
                style: TextStyle(fontSize: 19, color: gold)),
            const SizedBox(height: 8),
            TextField(
                controller: duration,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'مدة الموعد بالدقائق')),
            Row(children: [
              Expanded(
                  child: ListTile(
                      title: const Text('بداية الدوام'),
                      subtitle: Text(workStart.format(context)),
                      onTap: () => pickTime(true))),
              Expanded(
                  child: ListTile(
                      title: const Text('نهاية الدوام'),
                      subtitle: Text(workEnd.format(context)),
                      onTap: () => pickTime(false))),
            ]),
            const Text('أيام الدوام'),
            Wrap(
                children: dayLabels.entries
                    .map((e) => SizedBox(
                        width: 110,
                        child: CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: Text(e.value,
                                style: const TextStyle(fontSize: 13)),
                            value: workDays.contains(e.key),
                            onChanged: (v) => setState(() {
                                  if (v == true) {
                                    workDays.add(e.key);
                                  } else {
                                    workDays.remove(e.key);
                                  }
                                }))))
                    .toList()),
            const SizedBox(height: 8),
            FilledButton.icon(
                onPressed: save,
                icon: const Icon(Icons.save),
                label: const Text('حفظ الإعدادات')),
            const Divider(height: 32),
            const Text('موقع قاعدة البيانات',
                style: TextStyle(fontSize: 19, color: gold)),
            const SizedBox(height: 6),
            SelectableText(currentDbPath,
                style: const TextStyle(fontSize: 12, color: muted)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
                onPressed: chooseDatabaseLocation,
                icon: const Icon(Icons.folder_open),
                label: const Text('تحديد / نقل مكان حفظ قاعدة البيانات')),
            const Divider(height: 32),
            Row(children: [
              const Expanded(
                  child: Text('المستخدمون والصلاحيات',
                      style: TextStyle(fontSize: 19, color: gold))),
              IconButton(
                  onPressed: addUser,
                  icon: const Icon(Icons.person_add, color: gold))
            ]),
            FutureBuilder<List<Map<String, Object?>>>(
                future: ClinicDatabase.instance.listUsers(),
                builder: (c, s) {
                  final users = s.data ?? [];
                  return Column(
                      children: users
                          .map((u) => Card(
                              color: card,
                              child: SwitchListTile(
                                  title: Text(
                                      '${u['display_name']} (${u['username']})'),
                                  subtitle: Text(
                                      '${u['role']} • ${u['active'] == 1 ? 'نشط' : 'موقوف'}'),
                                  value: u['active'] == 1,
                                  onChanged: (v) async {
                                    await ClinicDatabase.instance
                                        .setUserActive(u['id'] as int, v);
                                    setState(() {});
                                  })))
                          .toList());
                }),
            const Divider(height: 32),
            const Text('النسخ الاحتياطي والاستعادة',
                style: TextStyle(fontSize: 19, color: gold)),
            const SizedBox(height: 8),
            FilledButton.icon(
                onPressed: backup,
                icon: const Icon(Icons.backup),
                label: const Text('إنشاء نسخة احتياطية واختيار مكانها')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
                onPressed: restore,
                icon: const Icon(Icons.restore),
                label: const Text('استعادة قاعدة بيانات من ملف')),
          ] else
            const Text('إعدادات الدوام والبيانات متاحة للمدير / الطبيب فقط.',
                style: TextStyle(color: muted)),
          const SizedBox(height: 20),
          const Text(
              'تنبيه أمني: هذه نسخة أولية. النسخ الاحتياطية غير مشفرة، وتخزين كلمات المرور الحالي يستخدم SHA-256 دون آلية إبطاء مخصصة. لا تستخدم بيانات مرضى حقيقية قبل مراجعة أمنية وقانونية متخصصة.',
              style: TextStyle(color: gold, fontSize: 12)),
        ]);
}

class StatCard extends StatelessWidget {
  final String title, value;
  final IconData icon;
  const StatCard(
      {super.key,
      required this.title,
      required this.value,
      required this.icon});
  @override
  Widget build(BuildContext context) {
    final valueColor = title == 'المصروفات' || title == 'الديون'
        ? negative
        : title == 'الإيرادات' || title == 'الخزنة'
            ? positive
            : (clinicDarkMode.value ? Colors.white : Colors.black);
    return SizedBox(
        width: 155,
        child: Card(
            color: card,
            child: Padding(
                padding: const EdgeInsets.all(15),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: gold, size: 27),
                      const SizedBox(height: 10),
                      Text(value,
                          style: TextStyle(
                              color: valueColor,
                              fontSize: 24,
                              fontWeight: FontWeight.bold)),
                      Text(title, style: const TextStyle(color: muted))
                    ]))));
  }
}

class SimplePage extends StatelessWidget {
  final String title, subtitle;
  final IconData icon;
  const SimplePage(
      {super.key,
      required this.title,
      required this.icon,
      required this.subtitle});
  @override
  Widget build(BuildContext context) => Center(
      child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: gold, size: 56),
            const SizedBox(height: 14),
            Text(title, style: const TextStyle(fontSize: 24)),
            const SizedBox(height: 8),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(color: muted))
          ])));
}
