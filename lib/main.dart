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
  List<J> guide = [], draft = [], saved = [], advisorRequests = [];
  J advisorReview = {};
  bool advisorLoadFailed = false, advisorLoaded = false;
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
  String displayLabel(String value) => arabic ? (const <String,String>{'GPA':'المعدل التراكمي','All':'الكل','Available':'متاحة','Blocked':'غير متاحة','Sun':'الأحد','Mon':'الاثنين','Tue':'الثلاثاء','Wed':'الأربعاء','Thu':'الخميس','Fri':'الجمعة','Sat':'السبت','fail':'رسوب','pass':'نجاح','postpone':'تأجيل'}[value] ?? value) : value;
  void navigate(int i) {
    if ((i == 8 && !isAdmin) || (isAdmin && i != 8 && i != 9)) return;
    setState(() {
      index = i;
      notice = null;
      search.clear();
      filter = 'All';
    });
    if (scaffold.currentState?.isDrawerOpen == true) Navigator.pop(context);
    // Advisor feedback is loaded only after navigation, never by sign-in/profile.
    if (i == 7 && !isAdmin && !demo && service.connected && !busy) {
      perform(refreshAdvisorPanel);
    }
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

  void toast(String s, {bool success = false}) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(displayLabel(s)), backgroundColor: success ? green : ink));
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
    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 14, color: color),
          SizedBox(width: 5),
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
        style: TextStyle(
          fontSize: 25,
          fontWeight: FontWeight.w700,
          letterSpacing: -.6,
        ),
      ),
      if (detail != null) ...[
        SizedBox(height: 5),
        Text(
          detail,
          style: TextStyle(color: muted, fontSize: 14, height: 1.5),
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
        child: Icon(Icons.route_rounded, color: Colors.white, size: 26),
      ),
      SizedBox(width: 10),
      Expanded(child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Column(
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
          padding: EdgeInsets.fromLTRB(22, 27, 12, 30),
          child: brand(),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 25),
          child: smallLabel(t(t('WORKSPACE', 'مساحة العمل'), 'مساحة العمل')),
        ),
        space(10),
        Expanded(
          child: ListView(
            padding: EdgeInsets.symmetric(horizontal: 13),
            children: [
              for (int i = 0; i < destinations.length; i++) if (isAdmin ? i >= 8 : i != 8) ...[
                if (i == 5 || i == 8)
                  Padding(
                    padding: EdgeInsets.fromLTRB(12, 20, 0, 8),
                    child: smallLabel(
                      i == 5
                          ? t(t('PLANNING TOOLS', 'أدوات التخطيط'), 'أدوات التخطيط')
                          : t(t('MANAGE', 'الإدارة'), 'إدارة'),
                    ),
                  ),
                Padding(
                  padding: EdgeInsets.only(bottom: 4),
                  child: Material(
                    color: index == i ? lavender : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(9),
                      onTap: () => navigate(i),
                      child: Padding(
                        padding: EdgeInsets.symmetric(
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
                            SizedBox(width: 11),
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
        Divider(height: 1, color: line),
        Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: lavender,
                child: Text(
                  demo ? 'D' : (account ?? 'S')[0].toUpperCase(),
                  style: TextStyle(
                    color: purple,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      demo ? t('Demo student', 'طالب تجريبي') : account ?? t('Student', 'طالب'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    smallLabel(isAdmin ? t('Administrator', 'مسؤول') : t('Signed in', 'تم تسجيل الدخول')),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => navigate(9),
                icon: Icon(Icons.more_vert, size: 20),
              ),
            ],
          ),
        ),
      ],
    ),
  );
  Widget topbar(bool wide) => Container(
    height: 72,
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border(bottom: BorderSide(color: line)),
    ),
    padding: EdgeInsets.symmetric(horizontal: wide ? 28 : 12),
    child: Row(
      children: [
        if (!wide)
          IconButton(
            onPressed: () => scaffold.currentState?.openDrawer(),
            icon: Icon(Icons.menu),
          ),
        Expanded(
          child: Text(
            arabic ? destinations[index].ar : destinations[index].title,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        if (wide) pill('Term 2026-2', icon: Icons.calendar_today_outlined),
        SizedBox(width: 10),
        TextButton(
          onPressed: () => setState(() => arabic = !arabic),
          child: Text(
            arabic ? 'EN' : 'العربية',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
        IconButton(
          tooltip: t('Account settings', 'إعدادات الحساب'),
          onPressed: () => navigate(9),
          icon: Icon(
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
          padding: EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 440),
            child: card(
              Form(
                key: loginForm,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      brand(),
                      space(24),
                      heading(
                        creatingAccount ? t('Create your account', 'أنشئ حسابك') : t('Welcome to Masar', 'أهلاً بك في مسار'),
                        creatingAccount
                            ? t('Create a Masar account.', 'أنشئ حساب مسار.')
                            : t('Sign in with your email and password.', 'سجّل الدخول ببريدك الإلكتروني وكلمة المرور.'),
                      ),
                      space(24),
                      TextFormField(
                        controller: email,
                        enabled: !busy,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: [AutofillHints.email],
                        decoration: InputDecoration(
                          labelText: t('Email address', 'البريد الإلكتروني'),
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (v) => v == null || !v.trim().contains('@')
                            ? t('Enter a valid email address.', 'أدخل بريداً إلكترونياً صالحاً.') : null,
                      ),
                      space(12),
                      TextFormField(
                        controller: password,
                        enabled: !busy,
                        obscureText: !showPassword,
                        textInputAction: TextInputAction.done,
                        autofillHints: [creatingAccount ? AutofillHints.newPassword : AutofillHints.password],
                        decoration: InputDecoration(
                          labelText: t('Password', 'كلمة المرور'),
                          prefixIcon: Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: showPassword ? t('Hide password', 'إخفاء كلمة المرور') : t('Show password', 'إظهار كلمة المرور'),
                            onPressed: () => setState(() => showPassword = !showPassword),
                            icon: Icon(showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                          ),
                        ),
                        validator: (v) => v == null || v.isEmpty
                            ? t('Enter your password.', 'أدخل كلمة المرور.')
                            : creatingAccount && v.length < 6 ? t('Use at least 6 characters.', 'استخدم ستة أحرف على الأقل.') : null,
                        onFieldSubmitted: (_) => submitLogin(),
                      ),
                      if (notice != null) ...[
                        space(14),
                        Text(notice!, style: TextStyle(color: red)),
                      ],
                      space(22),
                      FilledButton(
                        onPressed: busy ? null : submitLogin,
                        child: busy
                            ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : Text(creatingAccount ? t('Create account', 'إنشاء حساب') : t('Sign in', 'تسجيل الدخول')),
                      ),
                      space(8),
                      TextButton(
                        onPressed: busy ? null : () => setState(() {
                          creatingAccount = !creatingAccount;
                          notice = null;
                          password.clear();
                        }),
                        child: Text(creatingAccount ? t('Already have an account? Sign in', 'لديك حساب؟ سجّل الدخول') : t('New to Masar? Create account', 'جديد في مسار؟ أنشئ حساباً')),
                      ),
                      space(12),
                      Text(
                        t('Your academic information stays private.', 'تبقى معلوماتك الأكاديمية خاصة.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
              padding: EdgeInsets.all(28),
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
                VerticalDivider(width: 1, color: line),
              ],
              Expanded(
                child: Column(
                  children: [
                    topbar(wide),
                    Expanded(
                      child:
                          loading
                              ? Center(child: CircularProgressIndicator())
                              : SingleChildScrollView(
                                key: ValueKey(index),
                                padding: EdgeInsets.all(wide ? 30 : 16),
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxWidth: 1220,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (demo)
                                          Container(
                                            padding: EdgeInsets.symmetric(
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
                                                Icon(
                                                  Icons.science_outlined,
                                                  color: purple,
                                                  size: 18,
                                                ),
                                                SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    t(
                                                      t('Demo workspace · synthetic academic record · no data sent to AI', 'مساحة تجريبية · سجل أكاديمي افتراضي · لا ترسل بيانات للذكاء الاصطناعي'),
                                                      'مساحة تجريبية · بيانات اصطناعية · لا تُرسل البيانات للذكاء الاصطناعي',
                                                    ),
                                                    style: TextStyle(
                                                      color: purple,
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ),
                                                if (wide)
                                                  TextButton(
                                                    onPressed:
                                                        () => navigate(9),
                                                    child: Text(
                                                      t('Connect account', 'ربط الحساب'),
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
                                                Icon(
                                                  Icons.info_outline,
                                                  color: red,
                                                ),
                                                SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    notice!,
                                                    style: TextStyle(
                                                      color: red,
                                                    ),
                                                  ),
                                                ),
                                                IconButton(
                                                  onPressed:
                                                      () => setState(
                                                        () => notice = null,
                                                      ),
                                                  icon: Icon(Icons.close),
                                                ),
                                              ],
                                            ),
                                            color: Color(0xFFFFF4F3),
                                          ),
                                          space(),
                                        ],
                                        if (busy)
                                          LinearProgressIndicator(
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
                                        Text(
                                          t('Masar · Advisory only. Never registers courses on your behalf.', 'مسار · للإرشاد فقط، لا يسجل المواد نيابة عنك.'),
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
                  padding: EdgeInsets.all(9),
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
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w800,
                letterSpacing: -.8,
              ),
            ),
            space(5),
            Text(detail, style: TextStyle(fontSize: 12, color: muted)),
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
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          space(5),
          Text(
            desc,
            style: TextStyle(fontSize: 13, color: muted, height: 1.5),
          ),
          space(13),
          Text(
            t(t('Open workspace', 'فتح مساحة العمل'), 'فتح الصفحة'),
            style: TextStyle(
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
          padding: EdgeInsets.all(26),
          decoration: BoxDecoration(
            gradient: LinearGradient(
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
                          Text(
                            t('YOUR NEXT SEMESTER', 'فصلك الدراسي القادم'),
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
                            style: TextStyle(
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
                            style: TextStyle(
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
                            child: Text(t('Build my schedule', 'إنشاء جدولي')),
                          ),
                        ],
                      ),
                    ),
                    if (c.maxWidth > 600) ...[
                      SizedBox(width: 40),
                      Container(
                        width: 160,
                        height: 160,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Icon(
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
            t('Cumulative GPA', 'المعدل التراكمي'),
            snapshot['gpa']?.toStringAsFixed(2) ?? '—',
            Icons.trending_up,
            t('Verified sample record', 'سجل نموذجي مؤكد'),
          ),
          stat(
            t('Completed credits', 'الساعات المقطوعة'),
            '${snapshot['completedCredits'] ?? '—'}',
            Icons.school_outlined,
            t('Credits completed', 'الساعات المنجزة'),
          ),
          stat(
            t('Eligible courses', 'المواد المتاحة'),
            '$n',
            Icons.check_circle_outline,
            t('Including corequisite options', 'بما فيها المتطلبات المتزامنة'),
          ),
          stat(
            t('Saved schedules', 'الجداول المحفوظة'),
            '${saved.length}',
            Icons.event_available_outlined,
            t('This session', 'هذه الجلسة'),
          ),
        ]),
        space(26),
        heading(t('Quick actions', 'إجراءات سريعة')),
        space(12),
        grid([
          quick(
            t('Study plan', 'الخطة الدراسية'),
            t('Review courses and grades before planning.', 'راجع المواد والعلامات قبل التخطيط.'),
            Icons.document_scanner_outlined,
            1,
          ),
          quick(
            t('What can I take?', 'ماذا يمكنني تسجيله؟'),
            t('Check eligibility and prerequisite rules.', 'تحقق من الأهلية والمتطلبات السابقة.'),
            Icons.fact_check_outlined,
            2,
          ),
          quick(
            t('Ask the guide', 'اسأل الدليل'),
            t('Search the official registration guide.', 'ابحث في دليل التسجيل الرسمي.'),
            Icons.menu_book_outlined,
            4,
          ),
        ], min: 240),
        space(24),
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading(t('Your planning journey', 'رحلة التخطيط')),
              space(14),
              for (final step in [
                (t('Confirm your study plan', 'أكد خطتك الدراسية'), confirmed, 1),
                (t('Explore eligible courses', 'استكشف المواد المتاحة'), eligibility['ok'] == true, 2),
                (t('Generate and compare schedules', 'أنشئ الجداول وقارن بينها'), schedule['ok'] == true, 3),
                (t('Save a preferred schedule', 'احفظ الجدول المفضل'), saved.isNotEmpty, 3),
              ]) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    step.$2 ? Icons.check_circle : Icons.radio_button_unchecked,
                    color: step.$2 ? green : muted,
                  ),
                  title: Text(
                    step.$1,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  trailing: Icon(Icons.chevron_right, color: muted),
                  onTap: () => navigate(step.$3),
                ),
                if (step.$3 != 3) Divider(height: 1, color: line),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget errorResult(J r) =>
      r.isEmpty
          ? SizedBox.shrink()
          : r['ok'] == true
          ? SizedBox.shrink()
          : card(
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: amber),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    '${r['message'] ?? r['code'] ?? 'Unable to retrieve a verified result.'}',
                    style: TextStyle(color: amber, height: 1.4),
                  ),
                ),
              ],
            ),
            color: Color(0xFFFFF9EC),
          );
  Widget sources(J r) {
    final list = rows(r['sources']);
    if (list.isEmpty) return SizedBox.shrink();
    return card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          heading(t('Sources from the guide', 'المصادر من الدليل')),
          space(8),
          for (final a in list)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                'Article ${a['article']} · ${a['title']}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
              subtitle: Text('Page ${a['page']}'),
              children: [
                Padding(
                  padding: EdgeInsets.all(12),
                  child: SelectableText(
                    '${a['quote']}',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(height: 1.6),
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
        throw Exception(t('Choose a PDF, PNG, JPG or WEBP report.', 'اختر تقريراً بصيغة PDF أو PNG أو JPG أو WEBP.'));
      }
      if (file.bytes == null || file.size == 0) {
        throw Exception(t('Could not read the selected file. Try choosing it again.', 'تعذرت قراءة الملف المحدد. اختره مجدداً.'));
      }
      if (file.size > 8000000) throw Exception(t('Reports must be smaller than 8 MB.', 'يجب ألا يتجاوز حجم التقرير ٨ ميغابايت.'));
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
          t('Study plan', 'الخطة الدراسية'),
          t('Upload your plan, resolve ambiguous entries, and confirm before using it.', 'ارفع خطتك وراجع البيانات غير الواضحة وأكدها قبل الاستخدام.'),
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
                child: Icon(
                  Icons.cloud_upload_outlined,
                  color: purple,
                  size: 37,
                ),
              ),
              space(14),
              Text(
                pickedFile ?? t('Upload your study plan', 'رفع الخطة الدراسية'),
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
              space(6),
              Text(
                t('PDF, PNG, JPG or WEBP · up to 8 MB · processed in memory', 'PDF أو PNG أو JPG أو WEBP · حتى ٨ ميغابايت · معالجة في الذاكرة'),
                style: TextStyle(color: muted),
              ),
              space(18),
              FilledButton.icon(
                onPressed: busy ? null : choosePlan,
                icon: Icon(Icons.upload_file),
                label: Text(t('Choose file', 'اختيار ملف')),
              ),
              space(10),
              Text(
                t('Your original file is never stored in Firebase Storage.', 'لا يتم تخزين ملفك الأصلي في Firebase Storage.'),
                style: TextStyle(color: muted, fontSize: 12),
              ),
            ],
          ),
        ),
        if(planStatus!=null) ...[space(),card(Row(children:[Icon(Icons.info_outline,color:purple),SizedBox(width:10),Expanded(child:Text(planStatus!))]),color:lavender)],
        space(),
        grid([
          stat(
            'GPA',
            '${snapshot['gpa'] ?? '—'}',
            Icons.stacked_line_chart,
            t('Synthetic or confirmed record', 'سجل تجريبي أو مؤكد'),
          ),
          stat(
            t('Completed credits', 'الساعات المقطوعة'),
            '${snapshot['completedCredits'] ?? '—'}',
            Icons.school_outlined,
            t('Verified totals needed', 'يلزم تأكيد المجاميع'),
          ),
          stat(
            t('Course attempts', 'محاولات دراسة المواد'),
            '${attempts.length}',
            Icons.list_alt,
            t('Review each row', 'راجع كل صف'),
          ),
        ]),
        space(),
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: heading(t('Course review', 'مراجعة المواد'))),
                  pill(
                    confirmed ? t('Confirmed', 'مؤكد') : t('Needs confirmation', 'بحاجة إلى تأكيد'),
                    color: confirmed ? green : amber,
                  ),
                ],
              ),
              space(12),
              if (attempts.isEmpty)
                Text(t('No course attempts available yet.', 'لا توجد محاولات دراسة بعد.')),
              for (final a in attempts)
                if (!demo && editingPlan) Padding(padding: EdgeInsets.symmetric(vertical:6),child:Row(children:[Expanded(flex:3,child:DropdownButtonFormField<String>(value: courses.any((c)=>c['code']==a['code'])?a['code'] as String?:null,isExpanded:true,decoration:InputDecoration(labelText:t('Course', 'المادة')),items:[for(final c in courses) DropdownMenuItem(value:c['code'] as String,child:Text('${c['code']} · ${c['name']}',overflow:TextOverflow.ellipsis))],onChanged:(v)=>setState((){a['code']=v;planChecked=false;}))),SizedBox(width:8),Expanded(child:DropdownButtonFormField<String>(value:gradeOptions.contains(a['grade'])?a['grade'] as String?:null,decoration:InputDecoration(labelText:t('Grade', 'العلامة'),helperText:a['sourceGrade']?.toString(),helperMaxLines:2),items:[for(final g in gradeOptions) DropdownMenuItem(value:g,child:Text(g))],onChanged:(v)=>setState((){a['grade']=v;planChecked=false;}))),IconButton(onPressed:()=>setState((){draft.remove(a);planChecked=false;}),icon:Icon(Icons.delete_outline))])) else ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.book_outlined, color: purple),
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
                OutlinedButton.icon(onPressed:busy?null:()=>setState((){if(!editingPlan){draft=rows(snapshot['attempts']);editingPlan=true;} draft.add({'code':null,'grade':null});confirmed=false;planChecked=false;}),icon:Icon(Icons.add),label:Text(t('Add course manually', 'إضافة مادة يدوياً'))),
                if(editingPlan)...[
                  Text(t('Review every extracted grade and enter the official printed totals. Blank future courses are excluded; non-graded or ambiguous statuses need reconciliation.', 'راجع جميع العلامات المستخرجة وأدخل المجاميع الرسمية. تستثنى المواد المستقبلية الفارغة وتراجع الحالات غير الواضحة.')),
                  space(8),
                  TextField(controller:reportedGpa,keyboardType:TextInputType.numberWithOptions(decimal:true),decoration:InputDecoration(labelText:t('Official GPA (out of 4)', 'المعدل الرسمي من ٤'))),
                  space(8),TextField(controller:reportedCredits,keyboardType:TextInputType.number,decoration:InputDecoration(labelText:t('Official completed credits', 'الساعات المقطوعة الرسمية'))),
                  CheckboxListTile(value:planChecked,onChanged:(v)=>setState(()=>planChecked=v??false),title:Text(t('I checked every attempt against my official study plan.', 'راجعت جميع المحاولات وفق خطتي الرسمية.'))),
                  FilledButton(onPressed:busy||!planChecked?null:()=>perform(()async{final r=await service.post('/plan/confirm',{'attempts':draft,'reviewed':true,'reportedGpa':reportedGpa.text,'reportedCredits':reportedCredits.text});snapshot=obj(r['snapshot']);confirmed=true;draft=[];editingPlan=false;eligibility={};schedule={};saved=[];toast(t('Study plan saved securely.', 'تم حفظ الخطة الدراسية بأمان.'));}),child:Text(t('Confirm & save plan', 'تأكيد وحفظ الخطة'))),
                ],
              ],
              if (demo) ...[
                Divider(color: line),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: planChecked,
                  onChanged: (v) => setState(() => planChecked = v ?? false),
                  title: Text(
                    t('I have reviewed the synthetic course record.', 'راجعت سجل المواد التجريبي.'),
                  ),
                ),
                FilledButton(
                  onPressed:
                      planChecked
                          ? () => setState(() {
                            confirmed = true;
                            toast(t('Demo plan confirmed', 'تم تأكيد الخطة التجريبية'));
                          })
                          : null,
                  child: Text(t('Confirm plan', 'تأكيد الخطة')),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> refreshEligibility() => perform(() async {
    eligibility = await action('eligibility', t('Check eligible courses', 'التحقق من المواد المتاحة'), '03', {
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
          t('What can I take?', 'ماذا يمكنني تسجيله؟'),
          t('Every course includes its eligibility status and registration-rule evidence.', 'تتضمن كل مادة حالة الأهلية وأدلة قواعد التسجيل.'),
        ),
        space(),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            FilledButton.icon(
              onPressed: busy ? null : refreshEligibility,
              icon: Icon(Icons.refresh),
              label: Text(t('Check eligibility', 'التحقق من الأهلية')),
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
                decoration: InputDecoration(
                  hintText: t('Search course name or code', 'ابحث باسم المادة أو رقمها'),
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              space(12),
              Wrap(
                spacing: 8,
                children: [
                  for (final f in ['All', 'Available', 'Blocked'])
                    ChoiceChip(
                      label: Text(displayLabel(f)),
                      selected: filter == f,
                      onSelected: (_) => setState(() => filter = f),
                    ),
                ],
              ),
              space(12),
              if (filtered.isEmpty)
                Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(t('No matching courses.', 'لا توجد مواد مطابقة.')),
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
                    style: TextStyle(fontWeight: FontWeight.w600),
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
    if (!confirmed) throw Exception(t('Confirm your academic record first.', 'أكد سجلك الأكاديمي أولاً.'));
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
        t('Build my schedule', 'إنشاء جدولي'),
        t('Describe your ideal semester. Confirm the conditions before generating schedules.', 'صف فصلك المثالي وأكد الشروط قبل إنشاء الجداول.'),
      ),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome, color: purple),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t('Tell Masar what you need', 'أخبر مسار بما تحتاجه'),
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                ),
                pill(demo ? t('Local demo', 'عرض تجريبي محلي') : t('AI agent', 'مساعد الذكاء الاصطناعي')),
              ],
            ),
            space(12),
            TextField(
              controller: request,
              minLines: 3,
              maxLines: 5,
              decoration: InputDecoration(
                hintText:
                    t('I want 15 credits, no 8 AM lectures and Thursday free if possible.', 'أريد ١٥ ساعة دون محاضرات الثامنة صباحاً والخميس عطلة إن أمكن.'),
              ),
            ),
            space(10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ActionChip(
                  label: Text(t('12 credits · compact', '١٢ ساعة · جدول متقارب')),
                  onPressed:
                      () => setState(
                        () =>
                            request.text =
                                'I want 12 credits and a compact schedule.',
                      ),
                ),
                ActionChip(
                  label: Text('طلب بالعربي'),
                  onPressed:
                      () => setState(
                        () =>
                            request.text =
                                'بدي أسجل 15 ساعة وما بدي محاضرات الساعة 8 والخميس فاضي إذا بتقدر',
                      ),
                ),
                ActionChip(
                  label: Text(t('24-credit rule test', 'اختبار قاعدة ٢٤ ساعة')),
                  onPressed:
                      () => setState(() => request.text = 'I want 24 credits.'),
                ),
              ],
            ),
            space(16),
            FilledButton.icon(
              onPressed: busy ? null : understand,
              icon: Icon(Icons.psychology_outlined),
              label: Text(t('Interpret request', 'فهم الطلب')),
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
            heading(t('Confirm your conditions', 'تأكيد الشروط')),
            space(12),
            Text(
              t('Conditions must never be broken.', 'يجب الالتزام بجميع الشروط.'),
              style: TextStyle(color: muted),
            ),
            space(10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    t('Target credits', 'الساعات المطلوبة'),
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                IconButton(
                  onPressed:
                      () => setState(
                        () => creditTarget = math.max(1, creditTarget - 1),
                      ),
                  icon: Icon(Icons.remove_circle_outline, color: purple),
                ),
                Text(
                  '$creditTarget',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                IconButton(
                  onPressed:
                      () => setState(
                        () => creditTarget = math.min(30, creditTarget + 1),
                      ),
                  icon: Icon(Icons.add_circle_outline, color: purple),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Exclude 08:00 lectures', 'استبعاد محاضرات الساعة الثامنة')),
              value: noEight,
              onChanged: (v) => setState(() => noEight = v),
            ),
            Divider(color: line),
            heading(t('Flexible preferences', 'التفضيلات المرنة')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Keep Thursday free if possible', 'الخميس عطلة إن أمكن')),
              value: thursday,
              onChanged: (v) => setState(() => thursday = v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Compact timetable / minimize gaps', 'جدول متقارب وتقليل الفراغات')),
              value: compact,
              onChanged: (v) => setState(() => compact = v),
            ),
            space(12),
            FilledButton.icon(
              onPressed: busy ? null : generate,
              icon: Icon(Icons.calendar_month_outlined),
              label: Text(t('Confirm & generate schedules', 'تأكيد وإنشاء الجداول')),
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
            Expanded(child: heading(t('Your schedule options', 'خيارات جدولك'))),
            pill(
              schedule['exact'] == true ? t('Exact target', 'مطابق للهدف') : t('Alternative', 'بديل'),
              color: schedule['exact'] == true ? green : amber,
            ),
          ],
        ),
        space(8),
        if (schedule['note'] != null)
          Text('${schedule['note']}', style: TextStyle(color: muted)),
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
            t('Credits', 'الساعات'),
            '${m['credits']}',
            Icons.school_outlined,
            'Target ${creditTarget}',
          ),
          stat(
            t('Campus days', 'أيام الدوام'),
            '${m['campusDays']}',
            Icons.date_range_outlined,
            t('Days on campus', 'أيام الحضور'),
          ),
          stat(
            t('Gaps', 'الفراغات'),
            '${m['gapMinutes']} min',
            Icons.schedule,
            t('Between classes', 'بين المحاضرات'),
          ),
        ]),
        space(),
        card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading(t('Weekly timetable', 'الجدول الأسبوعي')),
              space(14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final day in ['Sun', 'Mon', 'Tue', 'Wed', 'Thu'])
                      Container(
                        width: 143,
                        margin: EdgeInsets.only(right: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: lavender,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                day,
                                textAlign: TextAlign.center,
                                style: TextStyle(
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
                                margin: EdgeInsets.only(bottom: 8),
                                padding: EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Color(0xFFF4F0FD),
                                  border: Border(
                                    left: BorderSide(color: purple, width: 3),
                                  ),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${s['start']} – ${s['end']}',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: purple,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    space(5),
                                    Text(
                                      '${s['name']}',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      'Section ${s['section']}',
                                      style: TextStyle(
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
                  subtitle: Text(t('Untimed section', 'شعبة دون موعد')),
                ),
              space(12),
              Divider(color: line),
              heading(t('Registration rules', 'قواعد التسجيل')),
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
                  padding: EdgeInsets.only(top: 14),
                  child: Text(
                    'Unmet preferred free day(s): ${(current['unmetPreferences'] as List).join(', ')}',
                    style: TextStyle(color: amber),
                  ),
                ),
              space(16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: busy?null:()=>perform(()async{
                      if(demo){saved.add(Map.of(current));toast(t('Saved to this demo session.', 'تم الحفظ في الجلسة التجريبية.'));return;}
                      final r=await service.post('/schedules/save',{'runId':schedule['runId'],'index':scheduleIndex,'acceptAlternative':schedule['exact']!=true});saved=rows(r['saved']);toast(t('Schedule saved to your account.', 'تم حفظ الجدول في حسابك.'));
                    }),
                    icon: Icon(Icons.bookmark_outline),
                    label: Text(
                      schedule['exact'] == true
                          ? t('Save schedule', 'حفظ الجدول')
                          : t('Accept alternative & save', 'قبول البديل وحفظه'),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => navigate(7),
                    child: Text(t('Request advisor review', 'طلب مراجعة المرشد')),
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
        t('Registration guide', 'دليل التسجيل'),
        t('Ask in Arabic or English. Answers are grounded in exact guide excerpts.', 'اسأل بالعربية أو الإنجليزية. الإجابات تستند إلى نصوص الدليل.'),
      ),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: guideSearch,
              decoration: InputDecoration(
                hintText: t('How many credits can I take on academic probation?', 'كم ساعة يمكنني تسجيلها تحت الإنذار الأكاديمي؟'),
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
              icon: Icon(Icons.search),
              label: Text(t('Search guide', 'البحث في الدليل')),
            ),
            space(12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final q in [
                  t('Academic probation', 'الإنذار الأكاديمي'),
                  t('Prerequisites', 'المتطلبات السابقة'),
                  t('Credit limit', 'الحد الأقصى للساعات'),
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
            heading(t('Browse all articles', 'تصفح جميع المواد القانونية')),
            for (final a in guide)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Article ${a['article']} · ${a['title']}'),
                subtitle: Text('Page ${a['page']}'),
                children: [
                  Padding(
                    padding: EdgeInsets.all(12),
                    child: SelectableText(
                      '${a['quote']}',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(height: 1.6),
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
    decoration: InputDecoration(labelText: t('Select course', 'اختر المادة')),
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
        t('What-if analysis', 'تحليل السيناريوهات'),
        t('See which courses depend on the course you fail, pass or postpone.', 'اعرف المواد التي تعتمد على المادة عند الرسوب أو النجاح أو التأجيل.'),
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
                    label: Text(displayLabel(s)),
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
              child: Text(t('Analyze impact', 'تحليل الأثر')),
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
              heading(t('Affected prerequisite paths', 'مسارات المتطلبات المتأثرة')),
              space(6),
              Text('${obj(whatIf['course'])['name']} · ${whatIf['scenario']}'),
              space(10),
              for (final c in rows(whatIf['dependentCourses']))
                ListTile(
                  leading: Icon(
                    Icons.account_tree_outlined,
                    color: purple,
                  ),
                  title: Text('${c['name']}'),
                  subtitle: Text('${c['code']}'),
                ),
              if (rows(whatIf['dependentCourses']).isEmpty)
                Text(t('No prerequisite-dependent courses found.', 'لا توجد مواد تعتمد على هذه المادة.')),
              Text('${whatIf['note']}', style: TextStyle(color: muted)),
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
        t('GPA simulator', 'محاكي المعدل'),
        t('Estimate your cumulative GPA based on verified grade rules.', 'قدّر معدلك التراكمي وفق قواعد العلامات.'),
      ),
      space(),
      grid([
        stat(
          t('Current GPA', 'المعدل الحالي'),
          '${snapshot['gpa'] ?? '—'}',
          Icons.trending_up,
          t('Current record', 'السجل الحالي'),
        ),
        stat(
          t('Projected GPA', 'المعدل المتوقع'),
          gpa['projectedGpa']?.toString() ?? '—',
          Icons.calculate_outlined,
          gpa['estimatedBase'] == true ? t('Approximate · estimated credit base', 'تقريبي · ساعات مقدرة') : t('Hypothetical only', 'افتراضي فقط'),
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
              decoration: InputDecoration(labelText: t('Expected grade', 'العلامة المتوقعة')),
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
              child: Text(t('Calculate projection', 'احسب المعدل المتوقع')),
            ),
          ],
        ),
      ),
      space(),
      errorResult(gpa),
      if (gpa['ok'] == true) ...[
        if (gpa['note'] != null) Text('${gpa['note']}', style: TextStyle(color: muted)),
        sources(gpa),
      ],
    ],
  );
  Widget advisorPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading(
        t('Advisor review', 'مراجعة المرشد'),
        t('Optional student-union review before confirming your schedule.', 'مراجعة اختيارية من اتحاد الطلبة قبل تأكيد الجدول.'),
      ),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.support_agent_outlined,
                  color: purple,
                  size: 40,
                ),
                SizedBox(width: 14),
                Expanded(child: heading(t('Schedule review', 'مراجعة الجدول'))),
                pill(
                  advisorRequested ? t('Draft prepared', 'تم إعداد المسودة') : t('Not requested', 'لم يتم الطلب'),
                  color: advisorRequested ? amber : muted,
                ),
              ],
            ),
            if(advisorLoadFailed) ...[
              space(12),
              Text(t('Advisor feedback is temporarily unavailable. Refresh to try again.', 'ملاحظات المرشد غير متاحة مؤقتاً. حدّث للمحاولة مجدداً.'), style:TextStyle(color:amber)),
            ] else if(advisorReview.isNotEmpty) ...[
              space(12),
              pill(t('Status: ${advisorReview['status'] ?? 'pending'}', 'الحالة: ${advisorReview['status'] ?? 'قيد المراجعة'}'), color: advisorReview['status']=='approved' ? green : amber),
              if((advisorReview['advisorMessage'] ?? '').toString().trim().isNotEmpty) ...[
                space(8),
                Text(t('Advisor feedback', 'ملاحظات المرشد'),style:TextStyle(fontWeight:FontWeight.w700)),
                space(4),
                Text('${advisorReview['advisorMessage']}'),
              ],
            ],
            if(!demo) ...[
              space(8),
              OutlinedButton.icon(onPressed:busy?null:()=>perform(refreshAdvisorPanel),icon:Icon(Icons.refresh),label:Text(t('Refresh feedback','تحديث الملاحظات'))),
            ],
            space(18),
            Text(
              saved.isEmpty
                  ? t('Save a suggested schedule first.', 'احفظ جدولاً مقترحاً أولاً.')
                  : t('${saved.length} saved schedule(s) available for review.', 'عدد الجداول المحفوظة المتاحة للمراجعة: ${saved.length}'),
            ),
            space(8),
            Text(
              t('Approval is required only for course loads above 18 credits; an actual authorized approval must be recorded on the server.', 'تلزم الموافقة للأحمال التي تتجاوز ١٨ ساعة، ويجب تسجيل موافقة معتمدة على الخادم.'),
            ),
            space(16),
            FilledButton(
              onPressed:
                  saved.isEmpty || busy
                      ? null
                      : () => perform(() async {
                        if(!demo){final r=await service.post('/advisor/request',{});if(r['advisorRequested']!=true) throw Exception(t('Could not save review draft.', 'تعذر حفظ مسودة المراجعة.'));}
                        advisorRequested=true;
                        toast(t('Review draft saved successfully. No advisor has been contacted.', 'تم حفظ مسودة المراجعة بنجاح. لم يتم التواصل مع أي مرشد.'), success:true);
                      }),
              child: Text(advisorRequested ? t('Update review draft', 'تحديث مسودة المراجعة') : t('Prepare review request', 'إعداد طلب المراجعة')),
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
      if (!file.name.toLowerCase().endsWith('.csv')) throw Exception(t('Choose a .csv file.', 'اختر ملف CSV.'));
      if (file.bytes == null || file.size == 0) throw Exception(t('Could not read the selected file. Please select it again.', 'تعذرت قراءة الملف. يرجى اختياره مجدداً.'));
      if (file.size > 1000000) throw Exception(t('CSV must be smaller than 1 MB.', 'يجب ألا يتجاوز ملف CSV ميغابايت واحداً.'));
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
        heading(catalog ? t('Course catalog', 'دليل المواد') : t('Term timetable', 'جدول الفصل')),
        space(8),
        Text(catalog ? t('Course codes, names, credits, prerequisites and difficulty.', 'أرقام المواد وأسماؤها وساعاتها ومتطلباتها وصعوبتها.') : t('Sections, days, meeting times and term.', 'الشعب والأيام والمواعيد والفصل.')),
        space(16),
        if(file != null) ...[
          Text(file, style: TextStyle(fontWeight: FontWeight.w600)),
          space(6),
          pill('$count rows validated', color: green, icon: Icons.check_circle_outline),
          space(12),
        ],
        OutlinedButton.icon(onPressed:busy?null:()=>chooseCsv(catalog),icon:Icon(Icons.upload_file),label:Text(file == null ? t('Select CSV', 'اختيار CSV') : t('Replace CSV', 'استبدال CSV'))),
        if(file != null) TextButton(onPressed:busy?null:()=>setState((){
          if(catalog){catalogBase64=null;catalogFile=null;catalogRows=null;}else{timetableBase64=null;timetableFile=null;timetableRows=null;}
        }),child:Text(t('Remove', 'إزالة'))),
      ],
    ));
  }

  Future<void> loadAdvisorReview() async {
    advisorReview={};advisorLoaded=false;
    try {
      final result=await service.post('/advisor/status',{});
      if(result['available']==false) { advisorLoadFailed=true; return; }
      advisorReview=obj(result);
      advisorLoadFailed=false;advisorLoaded=true;
    } catch (_) {
      advisorLoadFailed=true;
      rethrow;
    }
  }

  Future<void> refreshAdvisorPanel() async {
    try {
      if(isAdmin) { await loadAdvisorRequests(); }
      else { await loadAdvisorReview(); }
    } catch (_) {
      // Only the advisor panel shows this failure. It cannot affect sign-in.
    }
  }

  Future<void> loadAdvisorRequests() async {
    advisorRequests=[];advisorLoaded=false;
    try {
      final result=await service.post('/admin/advisor-requests',{});
      advisorRequests=rows(result['requests']);
      advisorLoadFailed=false;advisorLoaded=true;
    } catch (_) {
      advisorLoadFailed=true;
      rethrow;
    }
  }


  Future<void> reviewAdvisorRequest(J item) async {
    final controller=TextEditingController(text:(item['advisorMessage'] ?? '').toString());
    final approve=await showDialog<bool>(context:context,builder:(dialogContext)=>AlertDialog(
      title:Text(t('Approve schedule', 'الموافقة على الجدول')),
      content:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(t('Add optional edits or feedback for the student before approving.', 'أضف تعديلات أو ملاحظات اختيارية للطالب قبل الموافقة.')),
        space(12),
        TextField(controller:controller,maxLines:5,maxLength:5000,decoration:InputDecoration(labelText:t('Edits / feedback (optional)', 'التعديلات / الملاحظات (اختياري)'))),
      ]),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:Text(t('Cancel','إلغاء'))),
        FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:Text(t('Approve and send','موافقة وإرسال'))),
      ],
    ));
    if(approve==true) {
      await perform(()async{
        await service.post('/admin/advisor-requests/review',{'id':item['id'],'advisorMessage':controller.text.trim()});
        await loadAdvisorRequests();
        toast(t('Approved. Feedback is now available to the student.','تمت الموافقة وأصبحت الملاحظات متاحة للطالب.'),success:true);
      });
    }
    controller.dispose();
  }

  Widget adminPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading(t('Admin dashboard', 'لوحة الإدارة'),t('Manage academic data used by students and the AI advisor.', 'إدارة البيانات الأكاديمية المستخدمة من الطلبة والمساعد الذكي.')),
      space(),
      card(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Expanded(child:heading(t('Advisor review requests', 'طلبات مراجعة المرشد'),t('Student-submitted schedules waiting for review.', 'الجداول التي أرسلها الطلبة بانتظار المراجعة.'))),
          OutlinedButton.icon(onPressed:busy?null:()=>perform(refreshAdvisorPanel),icon:Icon(Icons.refresh),label:Text(t('Refresh','تحديث'))),
        ]),
        space(12),
        if(advisorLoadFailed) Text(t('Advisor review requests are temporarily unavailable. Refresh to try again.', 'طلبات مراجعة المرشد غير متاحة مؤقتاً. حدّث للمحاولة مجدداً.'),style:TextStyle(color:amber))
        else if(!advisorLoaded) Text(t('Select Refresh to load advisor requests.', 'اختر تحديث لتحميل طلبات المرشد.'),style:TextStyle(color:muted))
        else if(advisorRequests.isEmpty) Text(t('No advisor review requests yet.', 'لا توجد طلبات مراجعة حتى الآن.'),style:TextStyle(color:muted))
        else ...[
          Text(t('${advisorRequests.length} request(s)', '${advisorRequests.length} طلب/طلبات'),style:TextStyle(color:muted)),
          for(final q in advisorRequests) ...[
            Divider(color:line),
            ListTile(
              contentPadding:EdgeInsets.zero,
              leading:CircleAvatar(backgroundColor:lavender,child:Icon(Icons.support_agent_outlined,color:purple)),
              title:Text(t('Student ${q['studentRef'] ?? '—'} · ${q['dataset'] ?? ''}', 'طالب ${q['studentRef'] ?? '—'} · ${q['dataset'] ?? ''}')),
              subtitle:Text('${q['submittedAt'] ?? ''} · ${q['status'] ?? 'pending'}'),
              trailing:Wrap(mainAxisSize:MainAxisSize.min,spacing:8,children:[pill('${q['status'] ?? 'pending'}',color:q['status']=='approved'?green:amber),OutlinedButton(onPressed:busy?null:()=>reviewAdvisorRequest(q),child:Text(t('Review / approve','مراجعة / موافقة')))]),
            ),
            if(obj(q['schedule']).isNotEmpty) ...[
              Text(t('Schedule: ${obj(q['schedule'])['hours'] ?? '—'} credits', 'الجدول: ${obj(q['schedule'])['hours'] ?? '—'} ساعة'),style:TextStyle(fontWeight:FontWeight.w600)),
              for(final section in rows(obj(q['schedule'])['sections']))
                Padding(padding:EdgeInsetsDirectional.only(start:12,top:4),child:Text('${section['code'] ?? ''} · ${section['name'] ?? ''} · ${section['days'] ?? ''} ${section['start'] ?? ''}-${section['end'] ?? ''}',style:TextStyle(color:muted))),
            ],
          ],
        ],
      ])),
      space(),
      card(Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        heading(t('Data administration', 'إدارة البيانات'),t('Upload your catalog and timetable, review validation, then publish.', 'ارفع دليل المواد والجدول وراجع التحقق ثم انشرهما.')),
        space(16),
        DropdownButtonFormField<String>(
          value:service.dataset,
          decoration:InputDecoration(labelText:t('Dataset to update', 'مجموعة البيانات المراد تحديثها')),
          items:[
            DropdownMenuItem(value:'primary',child:Text(t('Primary catalog / timetable', 'دليل المواد والجدول الأساسي'))),
            DropdownMenuItem(value:'alternate',child:Text(t('Alternate catalog / timetable', 'دليل المواد والجدول البديل'))),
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
        heading(t('Save changes', 'حفظ التغييرات'),t('Validated data will be published to Firestore and used by the academic advisor. No original files are stored.', 'ستنشر البيانات المتحققة في Firestore لاستخدام المرشد الأكاديمي دون تخزين الملفات الأصلية.')),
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
          icon:Icon(Icons.save_outlined),
          label:Text(t('Save changes', 'حفظ التغييرات')),
        ),
        if(adminStatus!=null) ...[space(14),Text(adminStatus!,style:TextStyle(color:green,fontWeight:FontWeight.w600))],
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
    // Sign-in requires only Firebase authentication and the authenticated profile.
    // Never make advisor status/list requests here, even if they might succeed.
    advisorReview={};advisorRequests=[];advisorLoadFailed=false;advisorLoaded=false;
  }
  Widget settingsPage() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      heading(t('Settings', 'الإعدادات'), t('Manage your account and the workspace.', 'إدارة حسابك ومساحة العمل.')),
      space(),
      card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading(demo ? t('Connect your account', 'ربط حسابك') : t('Signed in', 'تم تسجيل الدخول')),
            space(10),
            if (demo) ...[
              Text(
                'The preview uses synthetic data. Configure Firebase Authentication and the secured backend to use your real account.',
              ),
              space(14),
              TextField(
                controller: email,
                decoration: InputDecoration(labelText: t('Email address', 'البريد الإلكتروني')),
                keyboardType: TextInputType.emailAddress,
              ),
              space(10),
              TextField(
                controller: password,
                obscureText: true,
                decoration: InputDecoration(labelText: t('Password', 'كلمة المرور')),
              ),
              space(14),
              Wrap(spacing:10,runSpacing:8,children:[
                FilledButton(onPressed:busy?null:()=>connectAccount(false),child:Text(t('Sign in with Firebase', 'تسجيل الدخول عبر Firebase'))),
                OutlinedButton(onPressed:busy?null:()=>connectAccount(true),child:Text(t('Create account', 'إنشاء حساب'))),
              ]),
            ] else ...[
              Text(account ?? t('Account', 'الحساب')),
              space(10),
              DropdownButtonFormField<String>(value:service.dataset,decoration:InputDecoration(labelText:t('Academic dataset', 'مجموعة البيانات الأكاديمية')),items:[DropdownMenuItem(value:'primary',child:Text(t('Primary catalog / 2026-2', 'الدليل الأساسي / ٢٠٢٦-٢'))),DropdownMenuItem(value:'alternate',child:Text(t('Alternate catalog / timetable', 'دليل المواد والجدول البديل')))],onChanged:busy?null:(v)=>perform(()async{final old=service.dataset;service.dataset=v!;try{await loadProfile();}catch(e){service.dataset=old;rethrow;}})),
              space(10),
              OutlinedButton(onPressed:busy?null:()=>perform(()async{final yes=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(t('Delete academic record?', 'حذف السجل الأكاديمي؟')),content:Text(t('Your confirmed plan and saved schedules for this dataset will be permanently deleted.', 'سيتم حذف خطتك المؤكدة والجداول المحفوظة نهائياً.')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(t('Cancel', 'إلغاء'))),TextButton(onPressed:()=>Navigator.pop(c,true),child:Text(t('Delete', 'حذف')))]));if(yes==true){await service.post('/plan/delete',{'confirmed':true});await loadProfile();}}),child:Text(t('Delete academic data', 'حذف البيانات الأكاديمية'))),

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
                  advisorReview = {};
                  advisorRequests = [];
                  advisorLoadFailed = false;
                  advisorLoaded = false;
                  courseChoice = null;
                  expectedGrade = null;
                  search.clear();
                  request.clear();
                  guideSearch.clear();
                  reportedGpa.clear();
                  reportedCredits.clear();
                }),
                child: Text(t('Sign out', 'تسجيل الخروج')),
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
            heading(t('Privacy', 'الخصوصية')),
            space(12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.lock_outline, color: purple),
              title: Text(t('No original file storage', 'عدم تخزين الملفات الأصلية')),
              subtitle: Text(
                t('Study plans are intended to be processed in memory.', 'تتم معالجة الخطط الدراسية في الذاكرة.'),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.security_outlined, color: purple),
              title: Text(t('Server-only API credentials', 'بيانات اعتماد الخادم فقط')),
              subtitle: Text(
                t('OpenAI and n8n secrets must never be embedded in Flutter.', 'يجب عدم تضمين مفاتيح OpenAI وn8n السرية في Flutter.'),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t('Arabic navigation', 'اللغة العربية')),
              value: arabic,
              onChanged: (v) => setState(() => arabic = v),
            ),
          ],
        ),
      ),
    ],
  );
}
