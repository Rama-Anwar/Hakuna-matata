import 'dart:convert';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'service.dart';

const purple = Color(0xFF5B34C4),
    ink = Color(0xFF211A33),
    lavender = Color(0xFFEFEAFA),
    subtle = Color(0xFFF7F6FB),
    line = Color(0xFFE3DFED),
    muted = Color(0xFF746D83),
    green = Color(0xFF17825D),
    amber = Color(0xFF9A6312),
    red = Color(0xFFB54748);
void main() => runApp(const MasarApp());

class MasarApp extends StatelessWidget {
  const MasarApp({super.key, this.service});
  final MasarService? service;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Masar',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: purple,
        primary: purple,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: subtle,
      fontFamily: 'Roboto',
      fontFamilyFallback: const ['NotoSansArabic'],
      textTheme: ThemeData.light().textTheme.apply(
        bodyColor: ink,
        displayColor: ink,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: purple,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 17),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: purple,
          side: const BorderSide(color: line),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: const EdgeInsets.all(16),
        border: OutlineInputBorder(
          borderSide: const BorderSide(color: line),
          borderRadius: BorderRadius.circular(10),
        ),
        enabledBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: line),
          borderRadius: BorderRadius.circular(10),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: const BorderSide(color: purple, width: 1.5),
          borderRadius: BorderRadius.circular(10),
        ),
      ),
    ),
    home: Workspace(service: service),
  );
}

class Destination {
  final String title, ar, subtitle;
  final IconData icon;
  const Destination(this.title, this.ar, this.subtitle, this.icon);
}

const destinations = [
  Destination(
    'Overview',
    'نظرة عامة',
    'Your academic workspace',
    Icons.dashboard_outlined,
  ),
  Destination(
    'Study plan',
    'الخطة الدراسية',
    'Import and verify your academic record',
    Icons.school_outlined,
  ),
  Destination(
    'Course eligibility',
    'المواد المتاحة',
    'Know what you can register for',
    Icons.fact_check_outlined,
  ),
  Destination(
    'Schedule builder',
    'إنشاء الجدول',
    'Build a schedule that respects university rules',
    Icons.calendar_month_outlined,
  ),
  Destination(
    'Registration guide',
    'دليل التسجيل',
    'Find evidence in the original guide',
    Icons.menu_book_outlined,
  ),
  Destination(
    'What-if analysis',
    'ماذا لو؟',
    'Explore prerequisite dependencies',
    Icons.account_tree_outlined,
  ),
  Destination(
    'GPA simulator',
    'محاكي المعدل',
    'Explore hypothetical grades',
    Icons.calculate_outlined,
  ),
  Destination(
    'Advisor review',
    'مراجعة المرشد',
    'Request an optional student-union review',
    Icons.support_agent_outlined,
  ),
  Destination(
    'Admin',
    'الإدارة',
    'Validate catalog and timetable files',
    Icons.storage_outlined,
  ),
  Destination(
    'Settings',
    'الإعدادات',
    'Account and privacy',
    Icons.settings_outlined,
  ),
];

class Workspace extends StatefulWidget {
  const Workspace({super.key, this.service});
  final MasarService? service;
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  late final service = widget.service ?? MasarService();
  final loginForm = GlobalKey<FormState>();
  bool creatingAccount = false, showPassword = false;
  final scaffold = GlobalKey<ScaffoldState>();
  J snapshot = {},
      eligibility = {},
      interpretation = {},
      schedule = {},
      guideResult = {},
      whatIf = {},
      gpa = {};
  List<J> guide = [], draft = [], saved = [];
  bool isAdmin = false;
  String? catalogBase64, timetableBase64, catalogFile, timetableFile;
  int? catalogRows, timetableRows;
  bool loading = false,
      demo = false,
      arabic = false,
      busy = false,
      confirmed = false,
      planChecked = false,
      advisorRequested = false;
  int index = 0, scheduleIndex = 0;
  String? planStatus;
  String? pickedFile,
      adminFile,
      adminStatus,
      account,
      notice,
      courseChoice,
      expectedGrade;
  int creditTarget = 12;
  String filter = 'All';
  String scenario = 'postpone';
  bool noEight = true, thursday = true, compact = true;
  final search = TextEditingController(),
      request = TextEditingController(),
      guideSearch = TextEditingController(),
      email = TextEditingController(),
      password = TextEditingController(), reportedGpa=TextEditingController(), reportedCredits=TextEditingController();
  bool editingPlan=false;
  final gradeOptions=['A','A-','B+','B','B-','C+','C','C-','D+','D','F','W','I','P','IP','EX'];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      guide = rows(
        jsonDecode(await rootBundle.loadString('assets/guide.json')),
      );
    } catch (e) {
      notice = 'Could not load the registration guide: $e';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    for (final c in [search, request, guideSearch, email, password, reportedGpa, reportedCredits]) {
      c.dispose();
    }
    super.dispose();
  }

  List<J> get courses => rows(snapshot['courses']);
  J get activeSchedule =>
      rows(schedule['schedules']).isEmpty
          ? {}
          : rows(schedule['schedules'])[math.min(
            scheduleIndex,
            rows(schedule['schedules']).length - 1,
          )];
  String t(String en, String ar) => arabic ? ar : en;
  void navigate(int i) {
    if ((i == 8 && !isAdmin) || (isAdmin && i != 8 && i != 9)) return;
    setState(() {
      index = i;
      notice = null;
      search.clear();
      filter = 'All';
    });
    if (scaffold.currentState?.isDrawerOpen == true) Navigator.pop(context);
  }

  Future<void> perform(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      notice = null;
    });
    try {
      await fn();
    } catch (e) {
      notice = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void toast(String s) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(s), backgroundColor: ink));
  }

  Future<J> action(
    String operation,
    String message,
    String demoTool,
    J arguments, {
    J extra = const {},
  }) async {
    if (demo) return service.local(demoTool, arguments);
    return service.post('/agent', {
      'operation': operation,
      'message': message,
      'language': arabic ? 'ar' : 'en',
      ...extra,
    });
  }

  Widget smallLabel(String label, {Color color = muted}) => Text(
    label,
    style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w500),
  );
  Widget pill(String text, {Color color = purple, IconData? icon}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
        ],
        Text(
          text,
          style: TextStyle(
            color: color,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
  Widget card(
    Widget child, {
    EdgeInsets padding = const EdgeInsets.all(22),
    Color color = Colors.white,
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color,
      border: Border.all(color: line),
      borderRadius: BorderRadius.circular(15),
    ),
    child: child,
  );
  Widget heading(String title, [String? detail]) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w700,
          letterSpacing: -.6,
        ),
      ),
      if (detail != null) ...[
        const SizedBox(height: 5),
        Text(
          detail,
          style: const TextStyle(color: muted, fontSize: 14, height: 1.5),
        ),
      ],
    ],
  );
  Widget space([double h = 18]) => SizedBox(height: h);
  Widget brand() => Row(
    children: [
      Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: purple,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.route_rounded, color: Colors.white, size: 26),
      ),
      const SizedBox(width: 10),
      const Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'masar.',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w900,
              letterSpacing: -1.1,
            ),
          ),
          Text(
            'مسار  ·  STUDENT ADVISOR',
            style: TextStyle(
              color: muted,
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: .4,
            ),
          ),
        ],
      ))),
    ],
  );
  Widget nav() => Container(
    color: Colors.white,
    width: 252,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 27, 12, 30),
          child: brand(),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 25),
          child: smallLabel(t('WORKSPACE', 'مساحة العمل')),
        ),
        space(10),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 13),
            children: [
              for (int i = 0; i < destinations.length; i++) if (isAdmin ? i >= 8 : i != 8) ...[
                if (i == 5 || i == 8)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 20, 0, 8),
                    child: smallLabel(
                      i == 5
                          ? t('PLANNING TOOLS', 'أدوات التخطيط')
                          : t('MANAGE', 'إدارة'),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Material(
                    color: index == i ? lavender : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => navigate(i),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              destinations[i].icon,
                              size: 21,
                              color: index == i ? purple : muted,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Text(
                                arabic
                                    ? destinations[i].ar
                                    : destinations[i].title,
                                style: TextStyle(
                                  fontWeight:
                                      index == i
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                  color: index == i ? purple : ink,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                            if (index == i)
                              Container(
                                width: 4,
                                height: 18,
                                decoration: BoxDecoration(
                                  color: purple,
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1, color: line),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: lavender,
                child: Text(
                  demo ? 'D' : (account ?? 'S')[0].toUpperCase(),
                  style: const TextStyle(
                    color: purple,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      demo ? 'Demo student' : account ?? 'Student',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    smallLabel(isAdmin ? 'Administrator' : 'Signed in'),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => navigate(9),
                icon: const Icon(Icons.more_vert, size: 20),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  Widget topbar(bool wide) => Container(
    height: 72,
    decoration: const BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: line)),
    ),
    padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 12),
    child: Row(
      children: [
        if (!wide)
          IconButton(
            onPressed: () => scaffold.currentState?.openDrawer(),
            icon: const Icon(Icons.menu),
          ),
        Expanded(
          child: Text(
            arabic ? destinations[index].ar : destinations[index].title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        if (wide) pill('Term 2026-2', icon: Icons.calendar_today_outlined),
        const SizedBox(width: 10),
        TextButton(
          onPressed: () => setState(() => arabic = !arabic),
          child: Text(
            arabic ? 'EN' : 'العربية',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(
          tooltip: 'Account settings',
          onPressed: () => navigate(9),
          icon: const Icon(
            Icons.account_circle_outlined,
            color: purple,
            size: 25,
          ),
        ),
      ],
    ),
  );
  Widget loginPage() => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: card(
              Form(
                key: loginForm,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      brand(),
                      space(32),
                      heading(
                        creatingAccount ? 'Create your account' : 'Welcome to Masar',
                        creatingAccount
                            ? 'Start planning your academic journey.'
                            : 'Sign in to access your academic workspace.',
                      ),
                      space(24),
                      TextFormField(
                        controller: email,
                        enabled: !busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        decoration: const InputDecoration(
                          labelText: 'Email address',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (v) => v == null || !v.trim().contains('@')
                            ? 'Enter a valid email address.' : null,
                      ),
                      space(12),
                      TextFormField(
                        controller: password,
                        enabled: !busy,
                        obscureText: !showPassword,
                        textInputAction: TextInputAction.done,
                        autofillHints: [creatingAccount ? AutofillHints.newPassword : AutofillHints.password],
                        decoration: InputDecoration(
                          labelText: 'Password',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: showPassword ? 'Hide password' : 'Show password',
                            onPressed: () => setState(() => showPassword = !showPassword),
                            icon: Icon(showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                          ),
                        ),
                        validator: (v) => v == null || v.isEmpty
                            ? 'Enter your password.'
                            : creatingAccount && v.length < 6 ? 'Use at least 6 characters.' : null,
                        onFieldSubmitted: (_) => submitLogin(),
                      ),
                      if (notice != null) ...[
                        space(14),
                        Text(notice!, style: const TextStyle(color: red)),
                      ],
                      space(22),
                      FilledButton(
                        onPressed: busy ? null : submitLogin,
                        child: busy
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(creatingAccount ? 'Create account' : 'Sign in'),
                      ),
                      space(8),
                      TextButton(
                        onPressed: busy ? null : () => setState(() {
                          creatingAccount = !creatingAccount;
                          notice = null;
                          password.clear();
                        }),
                        child: Text(creatingAccount ? 'Already have an account? Sign in' : 'New to Masar? Create account'),
                      ),
                      space(12),
                      const Text(
                        'Your academic information is private to your account.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              padding: const EdgeInsets.all(28),
            ),
          ),
        ),
      ),
    ),
  );

  void submitLogin() {
    if (!busy && loginForm.currentState?.validate() == true) {
      connectAccount(creatingAccount);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (account == null || !service.connected) return loginPage();
    return LayoutBuilder(
    builder: (context, c) {
      final wide = c.maxWidth >= 950;
      return Directionality(
        textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
        child: Scaffold(
          key: scaffold,
          drawer: wide ? null : Drawer(child: nav()),
          body: Row(
            children: [
              if (wide) ...[
                nav(),
                const VerticalDivider(width: 1, color: line),
              ],
              Expanded(
                child: Column(
                  children: [
                    topbar(wide),
                    Expanded(
                      child:
                          loading
                              ? const Center(child: CircularProgressIndicator())
                              : SingleChildScrollView(
                                key: ValueKey(index),
                                padding: EdgeInsets.all(wide ? 30 : 16),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 1220,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (demo)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 9,
                                            ),
                                            decoration: BoxDecoration(
                                              color: lavender,
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Row(
                                              children: [
                                                const Icon(
                                                  Icons.science_outlined,
                                                  color: purple,
                                                  size: 18,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    t(
                                                      'Demo workspace · synthetic academic record · no data sent to AI',
                                                      'مساحة تجريبية · بيانات اصطناعية · لا تُرسل البيانات للذكاء الاصطناعي',
                                                    ),
                                                    style: const TextStyle(
                                                      color: purple,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),
                                                if (wide)
                                                  TextButton(
                                                    onPressed:
                                                        () => navigate(9),
                                                    child: const Text(
                                                      'Connect account',
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        space(22),
                                        if (notice != null) ...[
                                          card(
                                            Row(
                                              children: [
                                                const Icon(
                                                  Icons.info_outline,
                                                  color: red,
                                                ),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    notice!,
                                                    style: const TextStyle(
                                                      color: red,
                                                    ),
                                                  ),
                                                ),
                                                IconButton(
                                                  onPressed:
                                                      () => setState(
                                                        () => notice = null,
                                                      ),
                                                  icon: const Icon(Icons.close),
                                                ),
                                              ],
                                            ),
                                            color: const Color(0xFFFFF4F3),
                                          ),
                                          space(),
                                        ],
                                        if (busy)
                                          const LinearProgressIndicator(
                                            color: purple,
                                          ),
                                        switch (index) {
                                          0 => dashboard(),
                                          1 => studyPlan(),
                                          2 => eligiblePage(),
                                          3 => schedulePage(),
                                          4 => guidePage(),
                                          5 => whatIfPage(),
                                          6 => gpaPage(),
                                          7 => advisorPage(),
                                          8 => isAdmin ? adminPage() : dashboard(),
                                          _ => settingsPage(),
                                        },
                                        space(28),
                                        const Text(
                                          'Masar · Advisory only. Never registers courses on your behalf.',
                                          style: TextStyle(
                                            color: muted,
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  }
  Widget grid(List<Widget> tiles, {double min = 220}) => LayoutBuilder(
    builder: (context, c) {
      int count = (c.maxWidth / min).floor().clamp(1, tiles.length);
      double w = (c.maxWidth - 14 * (count - 1)) / count;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [for (final x in tiles) SizedBox(width: w, child: x)],
      );
    },
  );
  Widget stat(String label, String number, IconData icon, String detail) =>
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: smallLabel(label)),
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: lavender,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, color: purple, size: 19),
                ),
              ],
            ),
            space(7),
            Text(
              number,
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -.8,
              ),
            ),
            space(5),
            Text(detail, style: const TextStyle(fontSize: 12, color: muted)),
          ],
        ),
      );
  Widget quick(String title, String desc, IconData icon, int page) => card(
    InkWell(
      onTap: () => navigate(page),
      borderRadius: BorderRadius.circular(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: lavender,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, color: purple),
          ),
          space(16),
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          space(5),
          Text(
            desc,
            style: const TextStyle(fontSize: 13, color: muted, height: 1.5),
          ),
          space(13),
          Text(
            t('Open workspace', 'فتح الصفحة'),
            style: const TextStyle(
              color: purple,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    ),
  );
  Widget dashboard() {
    final n =
        rows(eligibility['courses'])
            .where(
              (c) =>
                  c['status'] == 'eligible' ||
                  c['status'] == 'requires_corequisite',
            )
            .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          t('Good to see you!', 'أهلاً بك!'),
          t('Plan your semester with confidence.', 'خطط لفصلك بثقة.'),
        ),
        space(),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(26),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [purple, Color(0xFF7A55D5)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(17),
          ),
          child: LayoutBuilder(
            builder:
                (context, c) => Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'YOUR NEXT SEMESTER',
                            style: TextStyle(
                              color: Color(0xFFE7DFFF),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1,
                            ),
                          ),
                          space(12),
                          Text(
                            t(
                              'A smarter path to your degree.',
                              'مسار أذكى نحو التخرج.',
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.7,
                              height: 1.12,
                            ),
                          ),
                          space(12),
                          Text(
                            t(
                              'Explore eligible courses, build a conflict-free schedule and understand every recommendation.',
                              'استكشف المواد المتاحة وأنشئ جدولاً دون تعارض.',
                            ),
                            style: const TextStyle(
                              color: Color(0xFFECE7FF),
                              fontSize: 15,
                              height: 1.5,
                            ),
                          ),
                          space(20),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: purple,
                            ),
                            onPressed: () => navigate(3),
                            child: const Text('Build my schedule'),
                          ),
                        ],
                      ),
                    ),
                    if (c.maxWidth > 600) ...[
                      const SizedBox(width: 40),
                      Container(
                        width: 160,
                        height: 160,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: const Icon(
                          Icons.calendar_month_rounded,
                          size: 95,
                          color: Color(0xFFE5DBFF),
                        ),
                      ),
                    ],
                  ],
                ),
          ),
        ),
        space(),
        grid([
          stat(
            'Cumulative GPA',
            snapshot['gpa']?.toStringAsFixed(2) ?? '—',
            Icons.trending_up,
            'Verified sample record',
          ),
          stat(
            'Completed credits',
            '${snapshot['completedCredits'] ?? '—'}',
            Icons.school_outlined,
            'Credits completed',
          ),
          stat(
            'Eligible courses',
            '$n',
            Icons.check_circle_outline,
            'Including corequisite options',
          ),
          stat(
            'Saved schedules',
            '${saved.length}',
            Icons.event_available_outlined,
            'This session',
          ),
        ]),
        space(26),
        heading(t('Quick actions', 'إجراءات سريعة')),
        space(12),
        grid([
          quick(
            'Study plan',
            'Review courses and grades before planning.',
            Icons.document_scanner_outlined,
            1,
          ),
          quick(
            'What can I take?',
            'Check eligibility and prerequisite rules.',
            Icons.fact_check_outlined,
            2,
          ),
          quick(
            'Ask the guide',
            'Search the official registration guide.',
            Icons.menu_book_outlined,
            4,
          ),
        ], min: 240),
        space(24),
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading('Your planning journey'),
              space(14),
              for (final step in [
                ('Confirm your study plan', confirmed, 1),
                ('Explore eligible courses', eligibility['ok'] == true, 2),
                ('Generate and compare schedules', schedule['ok'] == true, 3),
                ('Save a preferred schedule', saved.isNotEmpty, 3),
              ]) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    step.$2 ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: step.$2 ? green : muted,
                  ),
                  title: Text(
                    step.$1,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: const Icon(Icons.chevron_right, color: muted),
                  onTap: () => navigate(step.$3),
                ),
                if (step.$3 != 3) const Divider(height: 1, color: line),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget errorResult(J r) =>
      r.isEmpty
          ? const SizedBox.shrink()
          : r['ok'] == true
          ? const SizedBox.shrink()
          : card(
            Row(
              children: [
                const Icon(Icons.warning_amber_rounded, color: amber),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${r['message'] ?? r['code'] ?? 'Unable to retrieve a verified result.'}',
                    style: const TextStyle(color: amber, height: 1.4),
                  ),
                ),
              ],
            ),
            color: const Color(0xFFFFF9EC),
          );
  Widget sources(J r) {
    final list = rows(r['sources']);
    if (list.isEmpty) return const SizedBox.shrink();
    return card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heading('Sources from the guide'),
          space(8),
          for (final a in list)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                'Article ${a['article']} · ${a['title']}',
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              subtitle: Text('Page ${a['page']}'),
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    '${a['quote']}',
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(height: 1.6),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> choosePlan() async {
    if (busy || isAdmin) return;
    await perform(() async {
      final f = await FilePicker.platform.pickFiles(
        type: FileType.any, withData: true, allowMultiple: false,
      );
      if (f == null) return;
      final file = f.files.single;
      final extension = file.name.split('.').last.toLowerCase();
      if (!['pdf','png','jpg','jpeg','webp'].contains(extension)) {
        throw Exception('Choose a PDF, PNG, JPG or WEBP report.');
      }
      if (file.bytes == null || file.size == 0) {
        throw Exception('Could not read the selected file. Try choosing it again.');
      }
      if (file.size > 8000000) throw Exception('Reports must be smaller than 8 MB.');
      final result = await service.post('/plan/extract', {
        'fileBase64': base64Encode(file.bytes!),
        'extension': extension,
      });
      final next = result['dataset']?.toString();
      if (next != null && next != service.dataset) {
        final old = service.dataset;
        service.dataset = next;
        try { await loadProfile(); } catch (_) { service.dataset = old; rethrow; }
      }
      pickedFile=file.name;
      draft = rows(result['rows']);
      editingPlan=true;
      planStatus=result['message']?.toString();
      planChecked = false;
      confirmed = false;
      reportedGpa.clear();
      reportedCredits.clear();
    });
  }

  Widget studyPlan() {
    final attempts = editingPlan ? draft : rows(snapshot['attempts']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          'Study plan',
          'Upload your plan, resolve ambiguous entries, and confirm before using it.',
        ),
        space(),
        card(
          Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: lavender,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  Icons.cloud_upload_outlined,
                  color: purple,
                  size: 37,
                ),
              ),
              space(14),
              Text(
                pickedFile ?? 'Upload your study plan',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              space(6),
              const Text(
                'PDF, PNG, JPG or WEBP · up to 8 MB · processed in memory',
                style: TextStyle(color: muted),
              ),
              space(18),
              FilledButton.icon(
                onPressed: busy ? null : choosePlan,
                icon: const Icon(Icons.upload_file),
                label: const Text('Choose file'),
              ),
              space(10),
              const Text(
                'Your original file is never stored in Firebase Storage.',
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ),
        ),
        if(planStatus!=null) ...[space(),card(Row(children:[const Icon(Icons.info_outline,color:purple),const SizedBox(width:10),Expanded(child:Text(planStatus!))]),color:lavender)],
        space(),
        grid([
          stat(
            'GPA',
            '${snapshot['gpa'] ?? '—'}',
            Icons.stacked_line_chart,
            'Synthetic or confirmed record',
          ),
          stat(
            'Completed credits',
            '${snapshot['completedCredits'] ?? '—'}',
            Icons.school_outlined,
            'Verified totals needed',
          ),
          stat(
            'Course attempts',
            '${attempts.length}',
            Icons.list_alt,
            'Review each row',
          ),
        ]),
        space(),
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: heading('Course review')),
                  pill(
                    confirmed ? 'Confirmed' : 'Needs confirmation',
                    color: confirmed ? green : amber,
                  ),
                ],
              ),
              space(12),
              if (attempts.isEmpty)
                const Text('No course attempts available yet.'),
              for (final a in attempts)
                if (!demo && editingPlan) Padding(padding: const EdgeInsets.symmetric(vertical:6),child:Row(children:[Expanded(flex:3,child:DropdownButtonFormField<String>(value: courses.any((c)=>c['code']==a['code'])?a['code'] as String?:null,isExpanded:true,decoration:const InputDecoration(labelText:'Course'),items:[for(final c in courses) DropdownMenuItem(value:c['code'] as String,child:Text('${c['code']} · ${c['name']}',overflow:TextOverflow.ellipsis))],onChanged:(v)=>setState((){a['code']=v;planChecked=false;}))),const SizedBox(width:8),Expanded(child:DropdownButtonFormField<String>(value:gradeOptions.contains(a['grade'])?a['grade'] as String?:null,decoration:InputDecoration(labelText:'Grade',helperText:a['sourceGrade']?.toString(),helperMaxLines:2),items:[for(final g in gradeOptions) DropdownMenuItem(value:g,child:Text(g))],onChanged:(v)=>setState((){a['grade']=v;planChecked=false;}))),IconButton(onPressed:()=>setState((){draft.remove(a);planChecked=false;}),icon:const Icon(Icons.delete_outline))])) else ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.book_outlined, color: purple),
                  title: Text(
                    courses
                            .firstWhere(
                              (c) => c['code'] == a['code'],
                              orElse: () => {},
                            )['name']
                            ?.toString() ??
                        '${a['code'] ?? 'Unresolved course'}',
                  ),
                  subtitle: Text('${a['code'] ?? 'Unknown code'}'),
                  trailing: pill(
                    '${a['grade'] ?? 'Unresolved'}',
                    color: a['grade'] == null ? amber : green,
                  ),
                ),
              if (!demo) ...[
                OutlinedButton.icon(onPressed:busy?null:()=>setState((){if(!editingPlan){draft=rows(snapshot['attempts']);editingPlan=true;} draft.add({'code':null,'grade':null});confirmed=false;planChecked=false;}),icon:const Icon(Icons.add),label:const Text('Add course manually')),
                if(editingPlan)...[
                  const Text('Review every extracted grade and enter the official printed totals. Blank future courses are excluded; non-graded or ambiguous statuses need reconciliation.'),
                  space(8),
                  TextField(controller:reportedGpa,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Official GPA (out of 4)')),
                  space(8),TextField(controller:reportedCredits,keyboardType:TextInputType.number,decoration:const InputDecoration(labelText:'Official completed credits')),
                  CheckboxListTile(value:planChecked,onChanged:(v)=>setState(()=>planChecked=v??false),title:const Text('I checked every attempt against my official study plan.')),
                  FilledButton(onPressed:busy||!planChecked?null:()=>perform(()async{final r=await service.post('/plan/confirm',{'attempts':draft,'reviewed':true,'reportedGpa':reportedGpa.text,'reportedCredits':reportedCredits.text});snapshot=obj(r['snapshot']);confirmed=true;draft=[];editingPlan=false;eligibility={};schedule={};saved=[];toast('Study plan saved securely.');}),child:const Text('Confirm & save plan')),
                ],
              ],
              if (demo) ...[
                const Divider(color: line),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: planChecked,
                  onChanged: (v) => setState(() => planChecked = v ?? false),
                  title: const Text(
                    'I have reviewed the synthetic course record.',
                  ),
                ),
                FilledButton(
                  onPressed:
                      planChecked
                          ? () => setState(() {
                            confirmed = true;
                            toast('Demo plan confirmed');
                          })
                          : null,
                  child: const Text('Confirm plan'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> refreshEligibility() => perform(() async {
    eligibility = await action('eligibility', 'Check eligible courses', '03', {
      'snapshotJson': jsonEncode(snapshot),
    });
  });
  Widget eligiblePage() {
    final list = rows(eligibility['courses']);
    final q = search.text.toLowerCase();
    final filtered =
        list
            .where(
              (x) =>
                  (filter == 'All' ||
                      filter == 'Available' &&
                          [
                            'eligible',
                            'requires_corequisite',
                          ].contains(x['status']) ||
                      filter == 'Blocked' &&
                          ![
                            'eligible',
                            'requires_corequisite',
                          ].contains(x['status'])) &&
                  ('${x['name']} ${x['code']}'.toLowerCase().contains(q)),
            )
            .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        heading(
          'What can I take?',
          'Every course includes its eligibility status and registration-rule evidence.',
        ),
        space(),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: busy ? null : refreshEligibility,
              icon: const Icon(Icons.refresh),
              label: const Text('Check eligibility'),
            ),
            pill('${list.length} courses', icon: Icons.fact_check_outlined),
          ],
        ),
        space(),
        errorResult(eligibility),
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: search,
                onChanged: (_) => setState(() => {}),
                decoration: const InputDecoration(
                  hintText: 'Search course name or code',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              space(12),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in ['All', 'Available', 'Blocked'])
                    ChoiceChip(
                      label: Text(f),
                      selected: filter == f,
                      onSelected: (_) => setState(() => filter = f),
                    ),
                ],
              ),
              space(12),
              if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('No matching courses.'),
                ),
              for (final x in filtered)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.circle,
                    size: 10,
                    color:
                        x['status'] == 'eligible'
                            ? green
                            : x['status'] == 'requires_corequisite'
                            ? amber
                            : red,
                  ),
                  title: Text(
                    '${x['name']}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${x['code']} · ${x['credits']} credits · Difficulty ${x['difficulty']}/5',
                  ),
                  trailing: pill(
                    '${x['status']}'.replaceAll('_', ' '),
                    color:
                        x['status'] == 'eligible'
                            ? green
                            : x['status'] == 'requires_corequisite'
                            ? amber
                            : red,
                  ),
                  children: [
                    for (final reason in rows(x['reasons']))
                      ListTile(
                        title: Text(
                          '${reason['message'] ?? reason['code'] ?? 'See guide'}',
                        ),
                        subtitle: Text('Article ${reason['article'] ?? '—'}'),
                      ),
                  ],
                ),
            ],
          ),
        ),
        space(),
        sources(eligibility),
      ],
    );
  }

  J preferences() => {
    'conditions': {
      if (!demo) ...obj(interpretation['conditions']),
      'targetCredits': creditTarget,
      'excludedStartTimes': [
        if (!demo)
          ...((obj(interpretation['conditions'])['excludedStartTimes']
                      as List?) ??
                  [])
              .where((x) => x != '08:00'),
        if (noEight) '08:00',
      ],
    },
    'preferences': {
      if (!demo) ...obj(interpretation['preferences']),
      'freeDays': [
        if (!demo)
          ...((obj(interpretation['preferences'])['freeDays'] as List?) ?? [])
              .where((x) => x != 'Thu'),
        if (thursday) 'Thu',
      ],
      'compact': compact,
      'minimizeGaps': compact,
    },
  };
  Future<void> understand() => perform(() async {
    schedule = {};
    scheduleIndex = 0;
    if (demo) {
      final text = request.text.trim();
      if (text.isNotEmpty) {
        final normalized = text.replaceAllMapped(
          RegExp('[٠-٩]'),
          (m) => '٠١٢٣٤٥٦٧٨٩'.indexOf(m[0]!).toString(),
        );
        final match = RegExp(
          r'(\d+)\s*(?:credits?|credit hours?|ساعة|ساعات)',
          caseSensitive: false,
        ).firstMatch(normalized);
        if (match != null)
          creditTarget = int.parse(match[1]!);
        else {
          notice =
              'Demo text parsing only recognizes explicit credit hours. Use the structured controls to confirm all conditions.';
        }
        noEight = RegExp(
          r'(?:\b8\s*(?:am|AM)|08:00|الساعة\s*8)',
        ).hasMatch(normalized);
        thursday =
            normalized.toLowerCase().contains('thursday') ||
            normalized.contains('الخميس');
        compact = normalized.toLowerCase().contains('compact');
      }
      interpretation = service.local('01', {
        'preferencesJson': jsonEncode(preferences()),
      });
    } else {
      interpretation = await action('chat', request.text, '01', {});
      final cond = obj(interpretation['conditions']);
      final p = obj(interpretation['preferences']);
      creditTarget = (cond['targetCredits'] as num?)?.toInt() ?? creditTarget;
      noEight =
          (cond['excludedStartTimes'] as List?)?.contains('08:00') ?? false;
      thursday = (p['freeDays'] as List?)?.contains('Thu') ?? false;
      compact = p['compact'] == true;
    }
  });
  Future<void> generate() => perform(() async {
    if (!confirmed) throw Exception('Confirm your academic record first.');
    schedule = await action(
      'generate_schedule',
      'Generate my confirmed schedule',
      '04',
      {
        'snapshotJson': jsonEncode(snapshot),
        'confirmedPreferencesJson': jsonEncode(preferences()),
        'operation': 'generate_schedule',
      },
      extra: {'confirmedPreferences': preferences()},
    );
    scheduleIndex = 0;
  });
  Widget schedulePage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading(
        'Build my schedule',
        'Describe your ideal semester. Confirm the conditions before generating schedules.',
      ),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome, color: purple),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Tell Masar what you need',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                pill(demo ? 'Local demo' : 'AI agent'),
              ],
            ),
            space(12),
            TextField(
              controller: request,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                hintText:
                    'I want 15 credits, no 8 AM lectures and Thursday free if possible.',
              ),
            ),
            space(10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: const Text('12 credits · compact'),
                  onPressed:
                      () => setState(
                        () =>
                            request.text =
                                'I want 12 credits and a compact schedule.',
                      ),
                ),
                ActionChip(
                  label: const Text('طلب بالعربي'),
                  onPressed:
                      () => setState(
                        () =>
                            request.text =
                                'بدي أسجل 15 ساعة وما بدي محاضرات الساعة 8 والخميس فاضي إذا بتقدر',
                      ),
                ),
                ActionChip(
                  label: const Text('24-credit rule test'),
                  onPressed:
                      () => setState(() => request.text = 'I want 24 credits.'),
                ),
              ],
            ),
            space(16),
            FilledButton.icon(
              onPressed: busy ? null : understand,
              icon: const Icon(Icons.psychology_outlined),
              label: const Text('Interpret request'),
            ),
          ],
        ),
      ),
      space(),
      errorResult(interpretation),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading('Confirm your conditions'),
            space(12),
            const Text(
              'Conditions must never be broken.',
              style: TextStyle(color: muted),
            ),
            space(10),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Target credits',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  onPressed:
                      () => setState(
                        () => creditTarget = math.max(1, creditTarget - 1),
                      ),
                  icon: const Icon(Icons.remove_circle_outline, color: purple),
                ),
                Text(
                  '$creditTarget',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  onPressed:
                      () => setState(
                        () => creditTarget = math.min(30, creditTarget + 1),
                      ),
                  icon: const Icon(Icons.add_circle_outline, color: purple),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Exclude 08:00 lectures'),
              value: noEight,
              onChanged: (v) => setState(() => noEight = v),
            ),
            const Divider(color: line),
            heading('Flexible preferences'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Keep Thursday free if possible'),
              value: thursday,
              onChanged: (v) => setState(() => thursday = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Compact timetable / minimize gaps'),
              value: compact,
              onChanged: (v) => setState(() => compact = v),
            ),
            space(12),
            FilledButton.icon(
              onPressed: busy ? null : generate,
              icon: const Icon(Icons.calendar_month_outlined),
              label: const Text('Confirm & generate schedules'),
            ),
          ],
        ),
      ),
      space(),
      errorResult(schedule),
      if (schedule['ok'] == true) ...[
        scheduleResults(),
        space(),
        sources(schedule),
      ],
    ],
  );
  Widget scheduleResults() {
    final options = rows(schedule['schedules']);
    final current = activeSchedule;
    final m = obj(current['metrics']);
    final sections = rows(current['sections'])..sort(
      (a, b) => (a['start'] ?? '99:99').toString().compareTo(
        (b['start'] ?? '99:99').toString(),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: heading('Your schedule options')),
            pill(
              schedule['exact'] == true ? 'Exact target' : 'Alternative',
              color: schedule['exact'] == true ? green : amber,
            ),
          ],
        ),
        space(8),
        if (schedule['note'] != null)
          Text('${schedule['note']}', style: const TextStyle(color: muted)),
        space(10),
        Wrap(
          spacing: 8,
          children: [
            for (int i = 0; i < options.length; i++)
              ChoiceChip(
                label: Text('Option ${i + 1}'),
                selected: scheduleIndex == i,
                onSelected: (_) => setState(() => scheduleIndex = i),
              ),
          ],
        ),
        space(12),
        grid([
          stat(
            'Credits',
            '${m['credits']}',
            Icons.school_outlined,
            'Target ${creditTarget}',
          ),
          stat(
            'Campus days',
            '${m['campusDays']}',
            Icons.date_range_outlined,
            'Days on campus',
          ),
          stat(
            'Gaps',
            '${m['gapMinutes']} min',
            Icons.schedule,
            'Between classes',
          ),
        ]),
        space(),
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading('Weekly timetable'),
              space(14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final day in ['Sun', 'Mon', 'Tue', 'Wed', 'Thu'])
                      Container(
                        width: 143,
                        margin: const EdgeInsets.only(right: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: lavender,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                day,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: purple,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            space(8),
                            for (final s in sections.where(
                              (s) =>
                                  (s['days'] as List?)?.contains(day) ?? false,
                            ))
                              Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF4F0FD),
                                  border: const Border(
                                    left: BorderSide(color: purple, width: 3),
                                  ),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${s['start']} – ${s['end']}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: purple,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    space(5),
                                    Text(
                                      '${s['name']}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      'Section ${s['section']}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              for (final s in sections.where(
                (s) => (s['days'] as List?)?.isEmpty ?? false,
              ))
                ListTile(
                  title: Text('${s['name']}'),
                  subtitle: const Text('Untimed section'),
                ),
              space(12),
              const Divider(color: line),
              heading('Registration rules'),
              space(10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in rows(current['rules']))
                    pill(
                      '${r['rule']} · ${r['status'] == 'pass' ? 'Pass' : 'Seats unknown'}',
                      color: r['status'] == 'pass' ? green : amber,
                    ),
                ],
              ),
              if ((current['unmetPreferences'] as List?)?.isNotEmpty ?? false)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    'Unmet preferred free day(s): ${(current['unmetPreferences'] as List).join(', ')}',
                    style: const TextStyle(color: amber),
                  ),
                ),
              space(16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: busy?null:()=>perform(()async{
                      if(demo){saved.add(Map.of(current));toast('Saved to this demo session.');return;}
                      final r=await service.post('/schedules/save',{'runId':schedule['runId'],'index':scheduleIndex,'acceptAlternative':schedule['exact']!=true});saved=rows(r['saved']);toast('Schedule saved to your account.');
                    }),
                    icon: const Icon(Icons.bookmark_outline),
                    label: Text(
                      schedule['exact'] == true
                          ? 'Save schedule'
                          : 'Accept alternative & save',
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => navigate(7),
                    child: const Text('Request advisor review'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget guidePage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading(
        'Registration guide',
        'Ask in Arabic or English. Answers are grounded in exact guide excerpts.',
      ),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: guideSearch,
              decoration: const InputDecoration(
                hintText: 'How many credits can I take on academic probation?',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            space(12),
            FilledButton.icon(
              onPressed:
                  busy
                      ? null
                      : () => perform(() async {
                        guideResult = await action(
                          'chat',
                          guideSearch.text,
                          '02',
                          {'message': guideSearch.text, 'articleIdsJson': '[]'},
                        );
                      }),
              icon: const Icon(Icons.search),
              label: const Text('Search guide'),
            ),
            space(12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in [
                  'Academic probation',
                  'Prerequisites',
                  'Credit limit',
                  'وين موقف الباصات؟',
                ])
                  ActionChip(
                    label: Text(q),
                    onPressed: () => setState(() => guideSearch.text = q),
                  ),
              ],
            ),
          ],
        ),
      ),
      space(),
      errorResult(guideResult),
      if (guideResult['ok'] == true) sources(guideResult),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading('Browse all articles'),
            for (final a in guide)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Article ${a['article']} · ${a['title']}'),
                subtitle: Text('Page ${a['page']}'),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: SelectableText(
                      '${a['quote']}',
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(height: 1.6),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    ],
  );
  Widget coursePicker() => DropdownButtonFormField<String>(
    isExpanded: true,
    value: courseChoice,
    decoration: const InputDecoration(labelText: 'Select course'),
    items: [
      for (final c in courses)
        DropdownMenuItem(
          value: '${c['code']}',
          child: Text(
            '${c['name']} · ${c['code']}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (v) => setState(() => courseChoice = v),
  );
  Widget whatIfPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading(
        'What-if analysis',
        'See which courses depend on the course you fail, pass or postpone.',
      ),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            coursePicker(),
            space(14),
            Wrap(
              spacing: 8,
              children: [
                for (final s in ['postpone', 'fail', 'pass'])
                  ChoiceChip(
                    label: Text(s),
                    selected: scenario == s,
                    onSelected: (_) => setState(() => scenario = s),
                  ),
              ],
            ),
            space(15),
            FilledButton(
              onPressed:
                  busy || courseChoice == null
                      ? null
                      : () => perform(() async {
                        whatIf = await action(
                          'what_if',
                          'What happens if I $scenario course $courseChoice?',
                          '05',
                          {
                            'snapshotJson': jsonEncode(snapshot),
                            'courseCode': courseChoice,
                            'scenario': scenario,
                          }, extra:{'courseCode':courseChoice,'scenario':scenario},
                        );
                      }),
              child: const Text('Analyze impact'),
            ),
          ],
        ),
      ),
      space(),
      errorResult(whatIf),
      if (whatIf['ok'] == true) ...[
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading('Affected prerequisite paths'),
              space(6),
              Text('${obj(whatIf['course'])['name']} · ${whatIf['scenario']}'),
              space(10),
              for (final c in rows(whatIf['dependentCourses']))
                ListTile(
                  leading: const Icon(
                    Icons.account_tree_outlined,
                    color: purple,
                  ),
                  title: Text('${c['name']}'),
                  subtitle: Text('${c['code']}'),
                ),
              if (rows(whatIf['dependentCourses']).isEmpty)
                const Text('No prerequisite-dependent courses found.'),
              Text('${whatIf['note']}', style: const TextStyle(color: muted)),
            ],
          ),
        ),
        space(),
        sources(whatIf),
      ],
    ],
  );
  Widget gpaPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading(
        'GPA simulator',
        'Estimate your cumulative GPA based on verified grade rules.',
      ),
      space(),
      grid([
        stat(
          'Current GPA',
          '${snapshot['gpa'] ?? '—'}',
          Icons.trending_up,
          'Current record',
        ),
        stat(
          'Projected GPA',
          gpa['projectedGpa']?.toString() ?? '—',
          Icons.calculate_outlined,
          gpa['estimatedBase'] == true ? 'Approximate · estimated credit base' : 'Hypothetical only',
        ),
      ]),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            coursePicker(),
            space(14),
            DropdownButtonFormField<String>(
              value: expectedGrade,
              decoration: const InputDecoration(labelText: 'Expected grade'),
              items: [
                for (final g in [
                  'A',
                  'A-',
                  'B+',
                  'B',
                  'B-',
                  'C+',
                  'C',
                  'C-',
                  'D+',
                  'D',
                  'F',
                ])
                  DropdownMenuItem(value: g, child: Text(g)),
              ],
              onChanged: (v) => setState(() => expectedGrade = v),
            ),
            space(16),
            FilledButton(
              onPressed:
                  busy || expectedGrade == null || courseChoice == null
                      ? null
                      : () => perform(() async {
                        gpa = await action(
                          'gpa_simulation',
                          'Project my GPA if I get $expectedGrade in course $courseChoice',
                          '06',
                          {
                            'snapshotJson': jsonEncode(snapshot),
                            'simulationJson': jsonEncode([
                              {'code': courseChoice, 'grade': expectedGrade},
                            ]),
                          }, extra:{'courseCode':courseChoice,'grade':expectedGrade},
                        );
                      }),
              child: const Text('Calculate projection'),
            ),
          ],
        ),
      ),
      space(),
      errorResult(gpa),
      if (gpa['ok'] == true) ...[
        if (gpa['note'] != null) Text('${gpa['note']}', style: const TextStyle(color: muted)),
        sources(gpa),
      ],
    ],
  );
  Widget advisorPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading(
        'Advisor review',
        'Optional student-union review before confirming your schedule.',
      ),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.support_agent_outlined,
                  color: purple,
                  size: 40,
                ),
                const SizedBox(width: 14),
                Expanded(child: heading('Schedule review')),
                pill(
                  advisorRequested ? 'Draft prepared' : 'Not requested',
                  color: advisorRequested ? amber : muted,
                ),
              ],
            ),
            space(18),
            Text(
              saved.isEmpty
                  ? 'Save a suggested schedule first.'
                  : '${saved.length} saved schedule(s) available for review.',
            ),
            space(8),
            const Text(
              'Approval is required only for course loads above 18 credits; an actual authorized approval must be recorded on the server.',
            ),
            space(16),
            FilledButton(
              onPressed:
                  saved.isEmpty
                      ? null
                      : () => perform(() async {
                        if(!demo){final r=await service.post('/advisor/request',{});notice=r['message']?.toString();}else{notice='Demo review prepared. No advisor was contacted.';}
                        advisorRequested=true;
                      }),
              child: const Text('Prepare review request'),
            ),
          ],
        ),
      ),
    ],
  );
  Future<void> chooseCsv(bool catalog) async {
    if (!isAdmin || busy) return;
    await perform(() async {
      final picked = await FilePicker.platform.pickFiles(type: FileType.any, withData: true, allowMultiple: false);
      if (picked == null) return;
      final file = picked.files.single;
      if (!file.name.toLowerCase().endsWith('.csv')) throw Exception('Choose a .csv file.');
      if (file.bytes == null || file.size == 0) throw Exception('Could not read the selected file. Please select it again.');
      if (file.size > 1000000) throw Exception('CSV must be smaller than 1 MB.');
      final encoded = base64Encode(file.bytes!);
      final result = await service.post('/admin/validate', {'kind':catalog ? 'catalog' : 'timetable','csvBase64':encoded});
      if (catalog) { catalogBase64=encoded; catalogFile=file.name; catalogRows=result['rows'] as int; }
      else { timetableBase64=encoded; timetableFile=file.name; timetableRows=result['rows'] as int; }
      adminStatus=null;
    });
  }

  void clearAdminDraft() {
    catalogBase64=null; timetableBase64=null;
    catalogFile=null; timetableFile=null; catalogRows=null; timetableRows=null;
    adminStatus=null;
  }

  Widget uploadCard(bool catalog) {
    final file = catalog ? catalogFile : timetableFile;
    final count = catalog ? catalogRows : timetableRows;
    return card(Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(catalog ? Icons.table_chart_outlined : Icons.calendar_month_outlined,color:purple,size:34),
        space(14),
        heading(catalog ? 'Course catalog' : 'Term timetable'),
        space(8),
        Text(catalog ? 'Course codes, names, credits, prerequisites and difficulty.' : 'Sections, days, meeting times and term.'),
        space(16),
        if(file != null) ...[
          Text(file, style: const TextStyle(fontWeight: FontWeight.w600)),
          space(6),
          pill('$count rows validated', color: green, icon: Icons.check_circle_outline),
          space(12),
        ],
        OutlinedButton.icon(onPressed:busy?null:()=>chooseCsv(catalog),icon:const Icon(Icons.upload_file),label:Text(file == null ? 'Select CSV' : 'Replace CSV')),
        if(file != null) TextButton(onPressed:busy?null:()=>setState((){
          if(catalog){catalogBase64=null;catalogFile=null;catalogRows=null;}else{timetableBase64=null;timetableFile=null;timetableRows=null;}
        }),child:const Text('Remove')),
      ],
    ));
  }

  Widget adminPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading('Admin dashboard','Manage academic data used by students and the AI advisor.'),
      space(),
      card(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        heading('Data administration','Upload your catalog and timetable, review validation, then publish.'),
        space(16),
        DropdownButtonFormField<String>(
          value:service.dataset,
          decoration:const InputDecoration(labelText:'Dataset to update'),
          items:const [
            DropdownMenuItem(value:'primary',child:Text('Primary catalog / timetable')),
            DropdownMenuItem(value:'alternate',child:Text('Alternate catalog / timetable')),
          ],
          onChanged:busy?null:(v)=>perform(()async{final old=service.dataset;service.dataset=v!;try{await loadProfile();clearAdminDraft();}catch(e){service.dataset=old;rethrow;}}),
        ),
        space(),
        Text('Current dataset: ${courses.length} courses · ${rows(snapshot['sections']).length} sections'),
      ])),
      space(),
      grid([uploadCard(true),uploadCard(false)],min:300),
      space(),
      card(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        heading('Save changes','Validated data will be published to Firestore and used by the academic advisor. No original files are stored.'),
        space(14),
        FilledButton.icon(
          onPressed:busy || (catalogBase64==null && timetableBase64==null) ? null : ()=>perform(()async{
            final result=await service.post('/admin/save', {
              if(catalogBase64!=null) 'catalogBase64':catalogBase64,
              if(timetableBase64!=null) 'timetableBase64':timetableBase64,
            });
            await loadProfile();
            clearAdminDraft();
            adminStatus='Saved to Firestore: ${result['courses']} courses, ${result['sections']} matching sections. ${result['skipped']} unmatched sections excluded.';
          }),
          icon:const Icon(Icons.save_outlined),
          label:const Text('Save changes'),
        ),
        if(adminStatus!=null) ...[space(14),Text(adminStatus!,style:const TextStyle(color:green,fontWeight:FontWeight.w600))],
      ])),
    ],
  );
  Future<void> connectAccount(bool create)=>perform(()async{
    await service.signIn(email.text.trim(),password.text,create:create);
    try{await loadProfile();demo=false;account=email.text.trim();password.clear();index=isAdmin?8:0;creatingAccount=false;showPassword=false;search.clear();request.clear();guideSearch.clear();TextInput.finishAutofillContext();}catch(e){service.signOut();rethrow;}
  });
  Future<void> loadProfile()async{
    final record=await service.post('/profile',{});
    isAdmin=record['isAdmin']==true;
    snapshot=obj(record['snapshot']);confirmed=snapshot['confirmed']==true;
    eligibility={};schedule={};saved=rows(record['saved']);draft=[];editingPlan=false;planChecked=false;interpretation={};whatIf={};gpa={};guideResult={};courseChoice=null;expectedGrade=null;advisorRequested=record['advisorRequested']==true;reportedGpa.clear();reportedCredits.clear();
  }
  Widget settingsPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading('Settings', 'Manage your account and the workspace.'),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading(demo ? 'Connect your account' : 'Signed in'),
            space(10),
            if (demo) ...[
              const Text(
                'The preview uses synthetic data. Configure Firebase Authentication and the secured backend to use your real account.',
              ),
              space(14),
              TextField(
                controller: email,
                decoration: const InputDecoration(labelText: 'Email address'),
                keyboardType: TextInputType.emailAddress,
              ),
              space(10),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              space(14),
              Wrap(spacing:10,runSpacing:8,children:[
                FilledButton(onPressed:busy?null:()=>connectAccount(false),child:const Text('Sign in with Firebase')),
                OutlinedButton(onPressed:busy?null:()=>connectAccount(true),child:const Text('Create account')),
              ]),
            ] else ...[
              Text(account ?? 'Account'),
              space(10),
              DropdownButtonFormField<String>(value:service.dataset,decoration:const InputDecoration(labelText:'Academic dataset'),items:const [DropdownMenuItem(value:'primary',child:Text('Primary catalog / 2026-2')),DropdownMenuItem(value:'alternate',child:Text('Alternate catalog / timetable'))],onChanged:busy?null:(v)=>perform(()async{final old=service.dataset;service.dataset=v!;try{await loadProfile();}catch(e){service.dataset=old;rethrow;}})),
              space(10),
              OutlinedButton(onPressed:busy?null:()=>perform(()async{final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:const Text('Delete academic record?'),content:const Text('Your confirmed plan and saved schedules for this dataset will be permanently deleted.'),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:const Text('Cancel')),TextButton(onPressed:()=>Navigator.pop(c,true),child:const Text('Delete'))]));if(yes==true){await service.post('/plan/delete',{'confirmed':true});await loadProfile();}}),child:const Text('Delete academic data')),

              space(),
              OutlinedButton(
                onPressed: busy ? null : () => setState(() {
                  service.signOut();
                  account = null;
                  isAdmin = false;
                  planStatus = null;
                  pickedFile = null;
                  clearAdminDraft();
                  notice = null;
                  index = 0;
                  creatingAccount = false;
                  showPassword = false;
                  password.clear();
                  snapshot = {};
                  eligibility = {};
                  schedule = {};
                  guideResult = {};
                  interpretation = {};
                  whatIf = {};
                  gpa = {};
                  draft = [];
                  saved = [];
                  editingPlan = false;
                  confirmed = false;
                  planChecked = false;
                  advisorRequested = false;
                  courseChoice = null;
                  expectedGrade = null;
                  search.clear();
                  request.clear();
                  guideSearch.clear();
                  reportedGpa.clear();
                  reportedCredits.clear();
                }),
                child: const Text('Sign out'),
              ),
            ],
          ],
        ),
      ),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading('Privacy'),
            space(12),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.lock_outline, color: purple),
              title: Text('No original file storage'),
              subtitle: Text(
                'Study plans are intended to be processed in memory.',
              ),
            ),
            const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.security_outlined, color: purple),
              title: Text('Server-only API credentials'),
              subtitle: Text(
                'OpenAI and n8n secrets must never be embedded in Flutter.',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Arabic navigation'),
              value: arabic,
              onChanged: (v) => setState(() => arabic = v),
            ),
          ],
        ),
      ),
    ],
  );
}
