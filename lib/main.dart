import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as tz;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  timezone_data.initializeTimeZones();
  await ReminderService.instance.initialize();
  await ReminderService.instance.applySavedSettings();
  runApp(const DiaryApp());
}

class DiaryApp extends StatelessWidget {
  const DiaryApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFFB2CEB6),
      brightness: Brightness.dark,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Tagebuch',
      theme: ThemeData(
        colorScheme: colorScheme,
        useMaterial3: true,
        textTheme: GoogleFonts.quicksandTextTheme(
          ThemeData.dark().textTheme,
        ).apply(
          bodyColor: const Color(0xFFE8EEE8),
          displayColor: const Color(0xFFE8EEE8),
        ),
        scaffoldBackgroundColor: const Color(0xFF0B100D),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: const Color(0xFF17211B),
          indicatorColor: const Color(0xFFB2CEB6),
          labelTextStyle: WidgetStateProperty.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.selected)
                  ? const Color(0xFF0B100D)
                  : const Color(0xFF93A296),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
          iconTheme: WidgetStateProperty.resolveWith(
            (states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? const Color(0xFF0B100D)
                  : const Color(0xFF93A296),
            ),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFB2CEB6),
            side: const BorderSide(color: Color(0xFF2A3830)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF111814),
          hintStyle: const TextStyle(color: Color(0xFF4A554E)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFF1E2923)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: Color(0xFF1E2923)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: colorScheme.primary, width: 1.6),
          ),
        ),
      ),
      home: const DiaryHome(),
    );
  }
}

enum Mood { good, neutral, bad }

enum SleepQuality { good, medium, bad }

class DiaryEntry {
  const DiaryEntry({
    required this.dateKey,
    required this.text,
    required this.note,
    required this.mood,
    required this.sleepQuality,
    required this.audioPaths,
    this.aiDraft,
  });

  final String dateKey;
  final String text;
  final String note;
  final Mood mood;
  final SleepQuality sleepQuality;
  final List<String> audioPaths;
  final String? aiDraft;

  Map<String, Object?> toJson() => {
        'dateKey': dateKey,
        'text': text,
        'note': note,
        'mood': mood.name,
        'sleepQuality': sleepQuality.name,
        'audioPaths': audioPaths,
        'aiDraft': aiDraft,
      };

  factory DiaryEntry.fromJson(Map<String, Object?> json) {
    return DiaryEntry(
      dateKey: json['dateKey'] as String,
      text: json['text'] as String? ?? '',
      note: json['note'] as String? ?? '',
      mood: Mood.values.byName(json['mood'] as String? ?? Mood.neutral.name),
      sleepQuality: SleepQuality.values.byName(
        json['sleepQuality'] as String? ?? SleepQuality.medium.name,
      ),
      audioPaths: (json['audioPaths'] as List<dynamic>? ?? [])
          .map((path) => path.toString())
          .toList(),
      aiDraft: json['aiDraft'] as String?,
    );
  }
}

class DiaryStore {
  static const _prefix = 'diary_entry_';
  static const _indexKey = 'diary_entry_index';

  Future<DiaryEntry?> load(String dateKey) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_prefix$dateKey');
    if (raw == null) {
      return null;
    }

    return DiaryEntry.fromJson(jsonDecode(raw) as Map<String, Object?>);
  }

  Future<void> save(DiaryEntry entry) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        '$_prefix${entry.dateKey}', jsonEncode(entry.toJson()));
    final keys = prefs.getStringList(_indexKey) ?? <String>[];
    if (!keys.contains(entry.dateKey)) {
      keys.add(entry.dateKey);
      keys.sort((a, b) => b.compareTo(a));
      await prefs.setStringList(_indexKey, keys);
    }
  }

  Future<void> delete(String dateKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_prefix$dateKey');
    final keys = prefs.getStringList(_indexKey) ?? <String>[];
    keys.remove(dateKey);
    await prefs.setStringList(_indexKey, keys);
  }

  Future<List<DiaryEntry>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getStringList(_indexKey) ?? <String>[];
    final entries = <DiaryEntry>[];

    for (final key in keys) {
      final raw = prefs.getString('$_prefix$key');
      if (raw == null) {
        continue;
      }
      entries.add(DiaryEntry.fromJson(jsonDecode(raw) as Map<String, Object?>));
    }

    entries.sort((a, b) => b.dateKey.compareTo(a.dateKey));
    return entries;
  }
}

class DiaryHome extends StatefulWidget {
  const DiaryHome({super.key});

  @override
  State<DiaryHome> createState() => _DiaryHomeState();
}

class _DiaryHomeState extends State<DiaryHome> {
  int _selectedIndex = 0;
  int _historyRefresh = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          DashboardScreen(
            refreshToken: _historyRefresh,
            onOpenCalendar: () => setState(() => _selectedIndex = 1),
            onWrite: () => setState(() => _selectedIndex = 2),
          ),
          HistoryScreen(
            refreshToken: _historyRefresh,
            onChanged: _refreshHistory,
          ),
          TodayScreen(onSaved: _refreshHistory),
          JournalScreen(
            refreshToken: _historyRefresh,
            onChanged: _refreshHistory,
          ),
        ],
      ),
      bottomNavigationBar: _JournalBottomNav(
        selectedIndex: _selectedIndex,
        onChanged: (index) {
          setState(() => _selectedIndex = index);
        },
      ),
    );
  }

  void _refreshHistory() {
    setState(() => _historyRefresh++);
  }
}

class _JournalBottomNav extends StatelessWidget {
  const _JournalBottomNav({
    required this.selectedIndex,
    required this.onChanged,
  });

  final int selectedIndex;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        height: 122,
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 18),
        decoration: const BoxDecoration(
          color: Color(0xFF181C1A),
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _NavItem(
              index: 0,
              selectedIndex: selectedIndex,
              icon: Icons.home_rounded,
              label: 'Heute',
              onTap: onChanged,
            ),
            _NavItem(
              index: 1,
              selectedIndex: selectedIndex,
              icon: Icons.calendar_month_rounded,
              label: 'Kalender',
              onTap: onChanged,
            ),
            _NavItem(
              index: 2,
              selectedIndex: selectedIndex,
              icon: Icons.add_rounded,
              label: 'Schreiben',
              onTap: onChanged,
              prominent: true,
            ),
            _NavItem(
              index: 3,
              selectedIndex: selectedIndex,
              icon: Icons.menu_book_rounded,
              label: 'Journal',
              onTap: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.index,
    required this.selectedIndex,
    required this.icon,
    required this.label,
    required this.onTap,
    this.prominent = false,
  });

  final int index;
  final int selectedIndex;
  final IconData icon;
  final String label;
  final ValueChanged<int> onTap;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final selected = index == selectedIndex;
    final foreground =
        selected ? const Color(0xFF1E3525) : const Color(0xFFE0E3E0);
    final muted = selected ? const Color(0xFF1E3525) : const Color(0xFFC2C8C0);

    return GestureDetector(
      key: ValueKey('nav-$index'),
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap(index),
      child: SizedBox(
        width: prominent ? 88 : 82,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: prominent ? 64 : (selected ? 76 : 44),
              height: prominent ? 64 : (selected ? 56 : 36),
              decoration: BoxDecoration(
                color: selected || prominent
                    ? const Color(0xFFB2CEB6)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Icon(
                icon,
                size: prominent ? 34 : 28,
                color: prominent ? const Color(0xFF1E3525) : foreground,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: prominent ? const Color(0xFFE0E3E0) : muted,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.refreshToken,
    required this.onOpenCalendar,
    required this.onWrite,
  });

  final int refreshToken;
  final VoidCallback onOpenCalendar;
  final VoidCallback onWrite;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _store = DiaryStore();
  var _entries = <DiaryEntry>[];
  var _isLoading = true;
  ReminderSettings? _reminderSettings;

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadEntries();
    }
  }

  @override
  Widget build(BuildContext context) {
    final todayKey = _dateKey(DateTime.now());
    final todayEntry =
        _entries.where((entry) => entry.dateKey == todayKey).firstOrNull;
    final recentEntry =
        _entries.where((entry) => entry.dateKey != todayKey).firstOrNull;

    return SafeArea(
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
                    child: _TopBar(
                      title: 'Heute',
                      leadingIcon: Icons.calendar_today_rounded,
                      onLeadingPressed: widget.onOpenCalendar,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(40, 34, 40, 128),
                  sliver: SliverList.list(
                    children: [
                      Text(
                        _greeting(),
                        style:
                            Theme.of(context).textTheme.displaySmall?.copyWith(
                                  fontSize: 44,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0,
                                ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _formatFullDate(DateTime.now()),
                        style:
                            Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: const Color(0xFFC2C8C0),
                                  fontSize: 24,
                                ),
                      ),
                      const SizedBox(height: 72),
                      const _SmallCapsLabel('Wie fuehlst du dich?'),
                      const SizedBox(height: 26),
                      const _MoodEmojiGrid(),
                      const SizedBox(height: 64),
                      _PromptCard(
                        hasEntry: todayEntry != null,
                        onTap: widget.onWrite,
                      ),
                      const SizedBox(height: 16),
                      _ReminderCard(
                        settings: _reminderSettings,
                        onTap: _openReminderSettings,
                      ),
                      const SizedBox(height: 32),
                      const _SmallCapsLabel('Letzte Reflexion'),
                      const SizedBox(height: 14),
                      if (recentEntry == null)
                        _RecentReflectionCard(
                          title: 'Noch kein Rueckblick',
                          body:
                              'Speichere deinen ersten Eintrag, dann erscheint er hier.',
                          mood: Mood.neutral,
                          onTap: widget.onWrite,
                        )
                      else
                        _RecentReflectionCard(
                          title: _formatShortDate(recentEntry.dateKey),
                          body: _entryPreview(recentEntry),
                          mood: recentEntry.mood,
                          onTap: widget.onOpenCalendar,
                        ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _loadEntries() async {
    final entries = await _store.loadAll();
    final reminderSettings = await ReminderService.instance.loadSettings();
    if (!mounted) {
      return;
    }
    setState(() {
      _entries = entries;
      _reminderSettings = reminderSettings;
      _isLoading = false;
    });
  }

  Future<void> _openReminderSettings() async {
    final settings =
        _reminderSettings ?? await ReminderService.instance.loadSettings();
    if (!mounted) {
      return;
    }
    final changed = await showModalBottomSheet<ReminderSettings>(
      context: context,
      useSafeArea: true,
      backgroundColor: const Color(0xFF0B100D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _ReminderSettingsSheet(initialSettings: settings),
    );
    if (changed == null) {
      return;
    }
    await ReminderService.instance.saveSettings(changed);
    if (mounted) {
      setState(() => _reminderSettings = changed);
    }
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 11) {
      return 'Guten Morgen';
    }
    if (hour < 17) {
      return 'Guten Tag';
    }
    return 'Guten Abend';
  }
}

class JournalScreen extends StatefulWidget {
  const JournalScreen({
    super.key,
    required this.refreshToken,
    required this.onChanged,
  });

  final int refreshToken;
  final VoidCallback onChanged;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  final _store = DiaryStore();
  var _entries = <DiaryEntry>[];
  var _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void didUpdateWidget(covariant JournalScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadEntries();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(24, 12, 24, 8),
                    child: _TopBar(title: 'Journal'),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(24, 22, 24, 112),
                  sliver: SliverList.list(
                    children: [
                      Text(
                        'Tagebuch-Chronik',
                        style: Theme.of(context)
                            .textTheme
                            .headlineMedium
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0,
                            ),
                      ),
                      const SizedBox(height: 22),
                      if (_entries.isEmpty)
                        const _EmptyHistory()
                      else
                        for (final entry in _entries) ...[
                          _JournalEntryCard(
                            entry: entry,
                            onTap: () => _openEditor(entry),
                          ),
                          const SizedBox(height: 18),
                        ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _loadEntries() async {
    final entries = await _store.loadAll();
    if (!mounted) {
      return;
    }
    setState(() {
      _entries = entries;
      _isLoading = false;
    });
  }

  Future<void> _openEditor(DiaryEntry entry) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF0B100D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _EntryEditorSheet(entry: entry),
    );
    if (changed == true) {
      await _loadEntries();
      widget.onChanged();
    }
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}

String _dateKey(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}

String _formatFullDate(DateTime date) {
  const weekdays = [
    'Montag',
    'Dienstag',
    'Mittwoch',
    'Donnerstag',
    'Freitag',
    'Samstag',
    'Sonntag',
  ];
  const months = [
    'Januar',
    'Februar',
    'Maerz',
    'April',
    'Mai',
    'Juni',
    'Juli',
    'August',
    'September',
    'Oktober',
    'November',
    'Dezember',
  ];

  return '${weekdays[date.weekday - 1]}, ${date.day}. ${months[date.month - 1]}';
}

String _formatShortDate(String dateKey) {
  final parts = dateKey.split('-');
  if (parts.length != 3) {
    return dateKey;
  }

  const months = [
    'Jan',
    'Feb',
    'Maerz',
    'Apr',
    'Mai',
    'Juni',
    'Juli',
    'Aug',
    'Sept',
    'Okt',
    'Nov',
    'Dez',
  ];
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (month == null || day == null || month < 1 || month > 12) {
    return dateKey;
  }
  return '$day. ${months[month - 1]}';
}

String _entryTitle(DiaryEntry entry) {
  final text = entry.text.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) {
    return 'Unbenannter Eintrag';
  }
  final sentenceEnd = text.indexOf(RegExp(r'[.!?]'));
  final title = sentenceEnd > 8 ? text.substring(0, sentenceEnd) : text;
  return title.length <= 42 ? title : '${title.substring(0, 39)}...';
}

String _entryPreview(DiaryEntry entry) {
  final preview =
      entry.text.trim().isEmpty ? entry.note.trim() : entry.text.trim();
  return preview.isEmpty ? 'Kein Text gespeichert.' : preview;
}

class ReminderService {
  ReminderService._();

  static const _enabledKey = 'reminder_enabled';
  static const _hourKey = 'reminder_hour';
  static const _minuteKey = 'reminder_minute';

  static final instance = ReminderService._();
  final _notifications = FlutterLocalNotificationsPlugin();

  Future<void> initialize() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: false,
      requestSoundPermission: true,
    );

    await _notifications.initialize(
      settings: const InitializationSettings(android: android, iOS: ios),
    );
    await _notifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  Future<ReminderSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return ReminderSettings(
      enabled: prefs.getBool(_enabledKey) ?? true,
      hour: prefs.getInt(_hourKey) ?? 20,
      minute: prefs.getInt(_minuteKey) ?? 30,
    );
  }

  Future<void> saveSettings(ReminderSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enabledKey, settings.enabled);
    await prefs.setInt(_hourKey, settings.hour);
    await prefs.setInt(_minuteKey, settings.minute);
    await applySettings(settings);
  }

  Future<void> applySavedSettings() async {
    await applySettings(await loadSettings());
  }

  Future<void> applySettings(ReminderSettings settings) async {
    await _notifications.cancel(id: 1);
    if (settings.enabled) {
      await scheduleEveningReminder(settings);
    }
  }

  Future<void> scheduleEveningReminder(ReminderSettings settings) async {
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'daily_diary_reminder',
        'Tagebuch-Erinnerung',
        channelDescription: 'Abendliche Erinnerung fuer den Tagebucheintrag',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: DarwinNotificationDetails(),
    );

    await _notifications.zonedSchedule(
      id: 1,
      title: 'Zeit fuer deinen Eintrag',
      body: 'Halte kurz fest, was heute wichtig war.',
      scheduledDate: _nextReminder(settings),
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  tz.TZDateTime _nextReminder(ReminderSettings settings) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      settings.hour,
      settings.minute,
    );
    if (scheduled.isBefore(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}

class ReminderSettings {
  const ReminderSettings({
    required this.enabled,
    required this.hour,
    required this.minute,
  });

  final bool enabled;
  final int hour;
  final int minute;

  ReminderSettings copyWith({
    bool? enabled,
    int? hour,
    int? minute,
  }) {
    return ReminderSettings(
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
    );
  }

  String get label {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

class JournalAiService {
  JournalAiService._();

  static final instance = JournalAiService._();

  Future<String> polishText(String text) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    return _polishLocally(text);
  }

  Future<String> transcribeAudio(String audioPath) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    throw UnimplementedError(
      'Speech-to-Text braucht ein Backend, damit kein API-Key in der App liegt: $audioPath',
    );
  }

  String _polishLocally(String text) {
    final trimmed = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (trimmed.isEmpty) {
      return trimmed;
    }

    final first = trimmed[0].toUpperCase();
    final rest = trimmed.length > 1 ? trimmed.substring(1) : '';
    final sentence = '$first$rest';
    final hasPunctuation = RegExp(r'[.!?]$').hasMatch(sentence);
    return hasPunctuation ? sentence : '$sentence.';
  }
}

class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key, required this.onSaved});

  final VoidCallback onSaved;

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  final _entryController = TextEditingController();
  final _noteController = TextEditingController();
  final _store = DiaryStore();
  final _recorder = AudioRecorder();
  final _audioPaths = <String>[];
  final _dateKey = _formatDateKey(DateTime.now());

  Mood _mood = Mood.neutral;
  SleepQuality _sleepQuality = SleepQuality.medium;
  String? _aiDraft;
  bool _isRecording = false;
  bool _isPolishing = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadEntry();
  }

  @override
  void dispose() {
    _recorder.dispose();
    _entryController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel = _formatGermanDate(DateTime.now());

    return Scaffold(
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const _TopBar(title: 'Neuer Eintrag'),
                          const SizedBox(height: 32),
                          const _SmallCapsLabel('Heute'),
                          const SizedBox(height: 6),
                          Text(
                            dateLabel,
                            style: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 120),
                    sliver: SliverList.list(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF0B0F0D),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Column(
                            children: [
                              TextField(
                                controller: _entryController,
                                minLines: 12,
                                maxLines: 20,
                                textInputAction: TextInputAction.newline,
                                style: const TextStyle(
                                  fontSize: 18,
                                  height: 1.6,
                                  color: Color(0xFFE0E3E0),
                                ),
                                decoration: const InputDecoration(
                                  hintText: 'Beginne mit deinen Gedanken...',
                                  alignLabelWithHint: true,
                                  contentPadding: EdgeInsets.all(24),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 0, 16, 16),
                                child: _RecordingAction(
                                  isRecording: _isRecording,
                                  onPressed: _toggleRecording,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_audioPaths.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          _AudioList(audioPaths: _audioPaths),
                          const SizedBox(height: 10),
                          const _BackendNotice(),
                        ],
                        const SizedBox(height: 22),
                        const _SectionTitle(title: 'Stimmung'),
                        const SizedBox(height: 10),
                        _ChoiceRow<Mood>(
                          value: _mood,
                          items: const [
                            ChoiceItem(
                              Mood.good,
                              Icons.sentiment_satisfied_rounded,
                              'Gut',
                            ),
                            ChoiceItem(
                              Mood.neutral,
                              Icons.sentiment_neutral_rounded,
                              'Neutral',
                            ),
                            ChoiceItem(
                              Mood.bad,
                              Icons.sentiment_dissatisfied_rounded,
                              'Schwer',
                            ),
                          ],
                          onChanged: (value) => setState(() => _mood = value),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _isPolishing ? null : _createAiDraft,
                            icon: _isPolishing
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.auto_fix_high_rounded),
                            label: Text(
                              _isPolishing ? 'Verbessere...' : 'Verbessern',
                            ),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                            ),
                          ),
                        ),
                        if (_aiDraft != null) ...[
                          const SizedBox(height: 12),
                          _AiDraftPreview(
                            text: _aiDraft!,
                            onDiscard: () => setState(() => _aiDraft = null),
                            onApply: _applyAiDraft,
                          ),
                        ],
                        const SizedBox(height: 28),
                        const _SectionTitle(title: 'Schlaf'),
                        const SizedBox(height: 10),
                        _ChoiceRow<SleepQuality>(
                          value: _sleepQuality,
                          items: const [
                            ChoiceItem(
                              SleepQuality.good,
                              Icons.hotel_rounded,
                              'Gut',
                            ),
                            ChoiceItem(
                              SleepQuality.medium,
                              Icons.nights_stay_rounded,
                              'Mittel',
                            ),
                            ChoiceItem(
                              SleepQuality.bad,
                              Icons.bedtime_off_rounded,
                              'Schlecht',
                            ),
                          ],
                          onChanged: (value) =>
                              setState(() => _sleepQuality = value),
                        ),
                        const SizedBox(height: 28),
                        const _SectionTitle(title: 'Notiz'),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _noteController,
                          minLines: 4,
                          maxLines: 8,
                          style: const TextStyle(height: 1.4),
                          decoration: const InputDecoration(
                            hintText: 'Kleine Gedanken, Aufgaben oder Kontext.',
                            contentPadding: EdgeInsets.all(16),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 18),
        child: FilledButton.icon(
          onPressed: _saveEntry,
          icon: const Icon(Icons.check_rounded),
          label: const Text('Eintrag speichern'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB2CEB6),
            foregroundColor: const Color(0xFF0B100D),
            minimumSize: const Size.fromHeight(54),
            textStyle:
                const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  Future<void> _loadEntry() async {
    final entry = await _store.load(_dateKey);
    if (!mounted) {
      return;
    }

    if (entry != null) {
      _entryController.text = entry.text;
      _noteController.text = entry.note;
      _audioPaths
        ..clear()
        ..addAll(entry.audioPaths);
      setState(() {
        _mood = entry.mood;
        _sleepQuality = entry.sleepQuality;
        _aiDraft = entry.aiDraft;
        _isLoading = false;
      });
      return;
    }

    setState(() => _isLoading = false);
  }

  Future<void> _toggleRecording() async {
    if (_isRecording) {
      final path = await _recorder.stop();
      if (!mounted) {
        return;
      }

      setState(() {
        _isRecording = false;
        if (path != null) {
          _audioPaths.add(path);
        }
      });
      await _saveEntry(showMessage: false);
      _showMessage('Aufnahme gespeichert');
      return;
    }

    if (!await _recorder.hasPermission()) {
      _showMessage('Mikrofon-Zugriff wurde nicht erlaubt.');
      return;
    }

    final directory = await getApplicationDocumentsDirectory();
    final recordings = Directory('${directory.path}/recordings');
    if (!await recordings.exists()) {
      await recordings.create(recursive: true);
    }

    final path =
        '${recordings.path}/$_dateKey-${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: path,
    );

    if (mounted) {
      setState(() => _isRecording = true);
    }
  }

  Future<void> _createAiDraft() async {
    final original = _entryController.text.trim();
    if (original.isEmpty) {
      _showMessage('Schreibe oder sprich zuerst einen Eintrag.');
      return;
    }

    setState(() => _isPolishing = true);
    final draft = await JournalAiService.instance.polishText(original);
    if (!mounted) {
      return;
    }
    setState(() {
      _aiDraft = draft;
      _isPolishing = false;
    });
  }

  void _applyAiDraft() {
    final draft = _aiDraft;
    if (draft == null) {
      return;
    }

    setState(() {
      _entryController.text = draft;
      _aiDraft = null;
    });
  }

  Future<void> _saveEntry({bool showMessage = true}) async {
    await _store.save(
      DiaryEntry(
        dateKey: _dateKey,
        text: _entryController.text,
        note: _noteController.text,
        mood: _mood,
        sleepQuality: _sleepQuality,
        audioPaths: List.unmodifiable(_audioPaths),
        aiDraft: _aiDraft,
      ),
    );

    if (showMessage && mounted) {
      _showMessage('Eintrag gespeichert');
    }
    widget.onSaved();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  static String _formatDateKey(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }

  String _formatGermanDate(DateTime date) {
    const weekdays = [
      'Montag',
      'Dienstag',
      'Mittwoch',
      'Donnerstag',
      'Freitag',
      'Samstag',
      'Sonntag',
    ];
    const months = [
      'Januar',
      'Februar',
      'Maerz',
      'April',
      'Mai',
      'Juni',
      'Juli',
      'August',
      'September',
      'Oktober',
      'November',
      'Dezember',
    ];

    return '${weekdays[date.weekday - 1]}, ${date.day}. ${months[date.month - 1]}';
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
        ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    this.leadingIcon,
    this.onLeadingPressed,
  });

  final String title;
  final IconData? leadingIcon;
  final VoidCallback? onLeadingPressed;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 44,
          height: 44,
          child: leadingIcon == null
              ? null
              : IconButton(
                  onPressed: onLeadingPressed,
                  icon: Icon(leadingIcon, color: const Color(0xFFB2CEB6)),
                ),
        ),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xFFB2CEB6),
                  fontWeight: FontWeight.w700,
                ),
          ),
        ),
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFF272B29),
          ),
          child: const Text(
            'E',
            style: TextStyle(
              color: Color(0xFFE0E3E0),
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }
}

class _SmallCapsLabel extends StatelessWidget {
  const _SmallCapsLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: const Color(0xFFC2C8C0),
            fontWeight: FontWeight.w700,
            fontSize: 20,
            letterSpacing: 1.3,
          ),
    );
  }
}

class _MoodEmojiGrid extends StatelessWidget {
  const _MoodEmojiGrid();

  @override
  Widget build(BuildContext context) {
    const moods = [
      ('😌', 'Ruhig'),
      ('😊', 'Freudig'),
      ('🤔', 'Nachdenklich'),
      ('🥱', 'Muede'),
    ];

    return Row(
      children: [
        for (final mood in moods) ...[
          Expanded(
            child: Container(
              height: 162,
              decoration: BoxDecoration(
                color: const Color(0xFF0B0F0D),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(mood.$1, style: const TextStyle(fontSize: 42)),
                  const SizedBox(height: 16),
                  Text(
                    mood.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFC2C8C0),
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (mood != moods.last) const SizedBox(width: 12),
        ],
      ],
    );
  }
}

class _PromptCard extends StatelessWidget {
  const _PromptCard({required this.hasEntry, required this.onTap});

  final bool hasEntry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0B0F0D),
      borderRadius: BorderRadius.circular(32),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(32),
        child: Stack(
          children: [
            Positioned(
              right: -34,
              top: -36,
              child: Container(
                width: 132,
                height: 132,
                decoration: const BoxDecoration(
                  color: Color(0x2297B29B),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(160),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.lightbulb_rounded,
                        color: Color(0xFFB2CEB6),
                        size: 28,
                      ),
                      SizedBox(width: 12),
                      _SmallCapsLabel('Tagesimpuls'),
                    ],
                  ),
                  const SizedBox(height: 30),
                  Text(
                    hasEntry
                        ? 'Moechtest du heute noch etwas ergaenzen?'
                        : 'Was hat dich heute kurz laecheln lassen?',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: 36,
                          fontWeight: FontWeight.w700,
                          height: 1.3,
                        ),
                  ),
                  const SizedBox(height: 32),
                  Container(
                    padding: const EdgeInsets.only(top: 14),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: Color(0x55323633)),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.edit_rounded,
                            size: 18, color: Color(0xFF8D928B)),
                        SizedBox(width: 8),
                        Text(
                          'Tippen, um zu schreiben',
                          style: TextStyle(
                            color: Color(0xFF8D928B),
                            fontWeight: FontWeight.w600,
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
    );
  }
}

class _RecentReflectionCard extends StatelessWidget {
  const _RecentReflectionCard({
    required this.title,
    required this.body,
    required this.mood,
    required this.onTap,
  });

  final String title;
  final String body;
  final Mood mood;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0B0F0D),
      borderRadius: BorderRadius.circular(32),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(32),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _MoodBadge(mood: mood),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFFE0E3E0),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFC2C8C0),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({
    required this.settings,
    required this.onTap,
  });

  final ReminderSettings? settings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final settings = this.settings;
    final subtitle = settings == null
        ? 'Wird geladen'
        : settings.enabled
            ? 'Heute um ${settings.label}'
            : 'Ausgeschaltet';

    return Material(
      color: const Color(0xFF181C1A),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF1B2A22),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  color: Color(0xFFB2CEB6),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Abend-Erinnerung',
                      style: TextStyle(
                        color: Color(0xFFE0E3E0),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Color(0xFFC2C8C0),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF8D928B)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReminderSettingsSheet extends StatefulWidget {
  const _ReminderSettingsSheet({required this.initialSettings});

  final ReminderSettings initialSettings;

  @override
  State<_ReminderSettingsSheet> createState() => _ReminderSettingsSheetState();
}

class _ReminderSettingsSheetState extends State<_ReminderSettingsSheet> {
  late ReminderSettings _settings;

  @override
  void initState() {
    super.initState();
    _settings = widget.initialSettings;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF334139),
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            'Erinnerung',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
          ),
          const SizedBox(height: 18),
          SwitchListTile(
            value: _settings.enabled,
            onChanged: (value) {
              setState(() => _settings = _settings.copyWith(enabled: value));
            },
            title: const Text('Abends erinnern'),
            subtitle: const Text('Taegliche lokale Benachrichtigung'),
            contentPadding: EdgeInsets.zero,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _TimeDropdown(
                  label: 'Stunde',
                  value: _settings.hour,
                  values: List.generate(24, (index) => index),
                  onChanged: (value) {
                    setState(() => _settings = _settings.copyWith(hour: value));
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _TimeDropdown(
                  label: 'Minute',
                  value: _settings.minute,
                  values: const [0, 15, 30, 45],
                  onChanged: (value) {
                    setState(
                      () => _settings = _settings.copyWith(minute: value),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(_settings),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB2CEB6),
              foregroundColor: const Color(0xFF0B100D),
              minimumSize: const Size.fromHeight(54),
            ),
            child: const Text('Speichern'),
          ),
        ],
      ),
    );
  }
}

class _TimeDropdown extends StatelessWidget {
  const _TimeDropdown({
    required this.label,
    required this.value,
    required this.values,
    required this.onChanged,
  });

  final String label;
  final int value;
  final List<int> values;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final item in values)
          DropdownMenuItem(
            value: item,
            child: Text(item.toString().padLeft(2, '0')),
          ),
      ],
      onChanged: (value) {
        if (value != null) {
          onChanged(value);
        }
      },
    );
  }
}

class _JournalEntryCard extends StatelessWidget {
  const _JournalEntryCard({required this.entry, required this.onTap});

  final DiaryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF0B0F0D),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    _formatShortDate(entry.dateKey),
                    style: const TextStyle(
                      color: Color(0xFFC2C8C0),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  _MoodTag(mood: entry.mood),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                _entryTitle(entry),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
              ),
              const SizedBox(height: 10),
              Text(
                _entryPreview(entry),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFC2C8C0),
                  height: 1.55,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoodTag extends StatelessWidget {
  const _MoodTag({required this.mood});

  final Mood mood;

  @override
  Widget build(BuildContext context) {
    final isPositive = mood == Mood.good;
    final background =
        isPositive ? const Color(0x3397B29B) : const Color(0x3397B29B);
    final foreground =
        isPositive ? const Color(0xFFB2CEB6) : const Color(0xFFB2CEB6);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        switch (mood) {
          Mood.good => 'Gut',
          Mood.neutral => 'Neutral',
          Mood.bad => 'Schwer',
        },
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.refreshToken,
    this.onChanged,
  });

  final int refreshToken;
  final VoidCallback? onChanged;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _store = DiaryStore();
  var _entries = <DiaryEntry>[];
  var _isLoading = true;
  DateTime _visibleMonth = DateTime(DateTime.now().year, DateTime.now().month);

  @override
  void initState() {
    super.initState();
    _loadEntries();
  }

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadEntries();
    }
  }

  @override
  Widget build(BuildContext context) {
    final entriesByDate = {for (final entry in _entries) entry.dateKey: entry};

    return SafeArea(
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: _HistoryHeader(entryCount: _entries.length),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                  sliver: SliverList.list(
                    children: [
                      _CalendarPanel(
                        visibleMonth: _visibleMonth,
                        entriesByDate: entriesByDate,
                        onPreviousMonth: () => setState(
                          () => _visibleMonth = DateTime(
                            _visibleMonth.year,
                            _visibleMonth.month - 1,
                          ),
                        ),
                        onNextMonth: () => setState(
                          () => _visibleMonth = DateTime(
                            _visibleMonth.year,
                            _visibleMonth.month + 1,
                          ),
                        ),
                        onSelectEntry: _openEntry,
                      ),
                      const SizedBox(height: 24),
                      const _SectionTitle(title: 'Eintraege'),
                      const SizedBox(height: 10),
                      if (_entries.isEmpty)
                        const _EmptyHistory()
                      else
                        for (final entry in _entries) ...[
                          _EntryCard(
                            entry: entry,
                            onTap: () => _editEntry(entry),
                          ),
                          const SizedBox(height: 10),
                        ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Future<void> _loadEntries() async {
    final entries = await _store.loadAll();
    if (!mounted) {
      return;
    }
    setState(() {
      _entries = entries;
      _isLoading = false;
    });
  }

  void _openEntry(DiaryEntry entry) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF0B100D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(8)),
      ),
      builder: (context) => _EntryDetail(entry: entry),
    );
  }

  Future<void> _editEntry(DiaryEntry entry) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: const Color(0xFF0B100D),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _EntryEditorSheet(entry: entry),
    );
    if (changed == true) {
      await _loadEntries();
      widget.onChanged?.call();
    }
  }
}

class _HistoryHeader extends StatelessWidget {
  const _HistoryHeader({required this.entryCount});

  final int entryCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF111814),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.calendar_month_rounded,
            color: Color(0xFFB2CEB6),
            size: 24,
          ),
          const SizedBox(height: 16),
          Text(
            'Kalender',
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  color: const Color(0xFFE8EEE8),
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            entryCount == 1
                ? '1 gespeicherter Eintrag.'
                : '$entryCount gespeicherte Eintraege.',
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: const Color(0xFF93A296),
                ),
          ),
        ],
      ),
    );
  }
}

class _CalendarPanel extends StatelessWidget {
  const _CalendarPanel({
    required this.visibleMonth,
    required this.entriesByDate,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onSelectEntry,
  });

  final DateTime visibleMonth;
  final Map<String, DiaryEntry> entriesByDate;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final ValueChanged<DiaryEntry> onSelectEntry;

  @override
  Widget build(BuildContext context) {
    final firstDay = DateTime(visibleMonth.year, visibleMonth.month);
    final daysInMonth =
        DateTime(visibleMonth.year, visibleMonth.month + 1, 0).day;
    final leadingEmptyDays = firstDay.weekday - 1;
    final totalCells = leadingEmptyDays + daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF111814),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1E2923)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: onPreviousMonth,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  _formatMonth(visibleMonth),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
              IconButton(
                onPressed: onNextMonth,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              _WeekdayLabel('Mo'),
              _WeekdayLabel('Di'),
              _WeekdayLabel('Mi'),
              _WeekdayLabel('Do'),
              _WeekdayLabel('Fr'),
              _WeekdayLabel('Sa'),
              _WeekdayLabel('So'),
            ],
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: rowCount * 7,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
            ),
            itemBuilder: (context, index) {
              final day = index - leadingEmptyDays + 1;
              if (day < 1 || day > daysInMonth) {
                return const SizedBox.shrink();
              }

              final date = DateTime(visibleMonth.year, visibleMonth.month, day);
              final dateKey = _dateKey(date);
              final entry = entriesByDate[dateKey];
              final isToday = dateKey == _dateKey(DateTime.now());

              return _CalendarDay(
                day: day,
                isToday: isToday,
                hasEntry: entry != null,
                onTap: entry == null ? null : () => onSelectEntry(entry),
              );
            },
          ),
        ],
      ),
    );
  }

  static String _formatMonth(DateTime date) {
    const months = [
      'Januar',
      'Februar',
      'Maerz',
      'April',
      'Mai',
      'Juni',
      'Juli',
      'August',
      'September',
      'Oktober',
      'November',
      'Dezember',
    ];
    return '${months[date.month - 1]} ${date.year}';
  }

  static String _dateKey(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}

class _WeekdayLabel extends StatelessWidget {
  const _WeekdayLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: const Color(0xFF93A296),
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

class _CalendarDay extends StatelessWidget {
  const _CalendarDay({
    required this.day,
    required this.isToday,
    required this.hasEntry,
    required this.onTap,
  });

  final int day;
  final bool isToday;
  final bool hasEntry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final background = hasEntry
        ? const Color(0xFFB2CEB6)
        : isToday
            ? const Color(0xFF1B2A22)
            : const Color(0xFF0B100D);
    final foreground =
        hasEntry ? const Color(0xFF0B100D) : const Color(0xFFE8EEE8);

    return Material(
      color: background,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(
              '$day',
              style: TextStyle(
                color: foreground,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (hasEntry)
              const Positioned(
                bottom: 5,
                child: SizedBox(
                  width: 4,
                  height: 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0xFF0B100D),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({required this.entry, required this.onTap});

  final DiaryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final preview =
        entry.text.trim().isEmpty ? entry.note.trim() : entry.text.trim();

    return Material(
      color: const Color(0xFF111814),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: Color(0xFF1E2923)),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _MoodBadge(mood: entry.mood),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _formatDate(entry.dateKey),
                      style: const TextStyle(
                        color: Color(0xFFE8EEE8),
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      preview.isEmpty ? 'Kein Text gespeichert.' : preview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFF93A296),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF93A296)),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatDate(String dateKey) {
    final parts = dateKey.split('-');
    if (parts.length != 3) {
      return dateKey;
    }
    return '${parts[2]}.${parts[1]}.${parts[0]}';
  }
}

class _MoodBadge extends StatelessWidget {
  const _MoodBadge({required this.mood});

  final Mood mood;

  @override
  Widget build(BuildContext context) {
    final icon = switch (mood) {
      Mood.good => Icons.sentiment_satisfied_rounded,
      Mood.neutral => Icons.sentiment_neutral_rounded,
      Mood.bad => Icons.sentiment_dissatisfied_rounded,
    };
    final isPositive = mood == Mood.good;

    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: isPositive ? const Color(0xFF1B2A22) : const Color(0xFF1B2A22),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        icon,
        color: isPositive ? const Color(0xFFB2CEB6) : const Color(0xFFB2CEB6),
      ),
    );
  }
}

class _EntryEditorSheet extends StatefulWidget {
  const _EntryEditorSheet({required this.entry});

  final DiaryEntry entry;

  @override
  State<_EntryEditorSheet> createState() => _EntryEditorSheetState();
}

class _EntryEditorSheetState extends State<_EntryEditorSheet> {
  final _store = DiaryStore();
  late final TextEditingController _textController;
  late final TextEditingController _noteController;
  late Mood _mood;
  late SleepQuality _sleepQuality;
  late List<String> _audioPaths;

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: widget.entry.text);
    _noteController = TextEditingController(text: widget.entry.note);
    _mood = widget.entry.mood;
    _sleepQuality = widget.entry.sleepQuality;
    _audioPaths = List.of(widget.entry.audioPaths);
  }

  @override
  void dispose() {
    _textController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      minChildSize: 0.55,
      maxChildSize: 0.98,
      builder: (context, controller) {
        return ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF334139),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _EntryCard._formatDate(widget.entry.dateKey),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0,
                        ),
                  ),
                ),
                IconButton(
                  tooltip: 'Loeschen',
                  onPressed: _deleteEntry,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFB2CEB6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0B0F0D),
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: _textController,
                minLines: 10,
                maxLines: 18,
                style: const TextStyle(
                  fontSize: 18,
                  height: 1.6,
                  color: Color(0xFFE0E3E0),
                ),
                decoration: const InputDecoration(
                  hintText: 'Eintrag bearbeiten...',
                  contentPadding: EdgeInsets.all(24),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 22),
            const _SectionTitle(title: 'Stimmung'),
            const SizedBox(height: 10),
            _ChoiceRow<Mood>(
              value: _mood,
              items: const [
                ChoiceItem(Mood.good, Icons.sentiment_satisfied_rounded, 'Gut'),
                ChoiceItem(
                    Mood.neutral, Icons.sentiment_neutral_rounded, 'Neutral'),
                ChoiceItem(
                    Mood.bad, Icons.sentiment_dissatisfied_rounded, 'Schwer'),
              ],
              onChanged: (value) => setState(() => _mood = value),
            ),
            const SizedBox(height: 22),
            const _SectionTitle(title: 'Schlaf'),
            const SizedBox(height: 10),
            _ChoiceRow<SleepQuality>(
              value: _sleepQuality,
              items: const [
                ChoiceItem(SleepQuality.good, Icons.hotel_rounded, 'Gut'),
                ChoiceItem(
                    SleepQuality.medium, Icons.nights_stay_rounded, 'Mittel'),
                ChoiceItem(
                    SleepQuality.bad, Icons.bedtime_off_rounded, 'Schlecht'),
              ],
              onChanged: (value) => setState(() => _sleepQuality = value),
            ),
            const SizedBox(height: 22),
            const _SectionTitle(title: 'Notiz'),
            const SizedBox(height: 10),
            TextField(
              controller: _noteController,
              minLines: 4,
              maxLines: 8,
              decoration: const InputDecoration(
                hintText: 'Notiz bearbeiten...',
                contentPadding: EdgeInsets.all(16),
              ),
            ),
            if (_audioPaths.isNotEmpty) ...[
              const SizedBox(height: 22),
              _AudioList(audioPaths: _audioPaths),
            ],
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _saveEntry,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Aenderungen speichern'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFB2CEB6),
                foregroundColor: const Color(0xFF0B100D),
                minimumSize: const Size.fromHeight(54),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _saveEntry() async {
    await _store.save(
      DiaryEntry(
        dateKey: widget.entry.dateKey,
        text: _textController.text,
        note: _noteController.text,
        mood: _mood,
        sleepQuality: _sleepQuality,
        audioPaths: List.unmodifiable(_audioPaths),
        aiDraft: widget.entry.aiDraft,
      ),
    );
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _deleteEntry() async {
    final shouldDelete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eintrag loeschen?'),
        content: const Text('Das kann nicht rueckgaengig gemacht werden.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Loeschen'),
          ),
        ],
      ),
    );
    if (shouldDelete != true) {
      return;
    }
    await _store.delete(widget.entry.dateKey);
    if (mounted) {
      Navigator.of(context).pop(true);
    }
  }
}

class _EntryDetail extends StatelessWidget {
  const _EntryDetail({required this.entry});

  final DiaryEntry entry;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.82,
      minChildSize: 0.45,
      maxChildSize: 0.95,
      builder: (context, controller) {
        return ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF334139),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _EntryCard._formatDate(entry.dateKey),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0,
                  ),
            ),
            const SizedBox(height: 14),
            _EntryMeta(entry: entry),
            const SizedBox(height: 22),
            const _SectionTitle(title: 'Eintrag'),
            const SizedBox(height: 8),
            Text(
              entry.text.trim().isEmpty ? 'Kein Text gespeichert.' : entry.text,
              style: const TextStyle(
                color: Color(0xFFE8EEE8),
                fontSize: 17,
                height: 1.45,
              ),
            ),
            if (entry.note.trim().isNotEmpty) ...[
              const SizedBox(height: 24),
              const _SectionTitle(title: 'Notiz'),
              const SizedBox(height: 8),
              Text(
                entry.note,
                style: const TextStyle(
                  color: Color(0xFFC5CEC6),
                  fontSize: 16,
                  height: 1.4,
                ),
              ),
            ],
            if (entry.audioPaths.isNotEmpty) ...[
              const SizedBox(height: 24),
              _AudioList(audioPaths: entry.audioPaths),
            ],
          ],
        );
      },
    );
  }
}

class _EntryMeta extends StatelessWidget {
  const _EntryMeta({required this.entry});

  final DiaryEntry entry;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _MetaPill(
            icon: Icons.mood_rounded,
            label: 'Stimmung',
            value: _moodLabel(entry.mood),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _MetaPill(
            icon: Icons.bedtime_rounded,
            label: 'Schlaf',
            value: _sleepLabel(entry.sleepQuality),
          ),
        ),
      ],
    );
  }

  String _moodLabel(Mood mood) {
    return switch (mood) {
      Mood.good => 'Gut',
      Mood.neutral => 'Neutral',
      Mood.bad => 'Schlecht',
    };
  }

  String _sleepLabel(SleepQuality sleep) {
    return switch (sleep) {
      SleepQuality.good => 'Gut',
      SleepQuality.medium => 'Mittel',
      SleepQuality.bad => 'Schlecht',
    };
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111814),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1E2923)),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFFB2CEB6)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: const Color(0xFF93A296),
                        fontWeight: FontWeight.w800,
                      ),
                ),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF111814),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1E2923)),
      ),
      child: const Text(
        'Noch keine gespeicherten Eintraege. Speichere deinen ersten Tag unter Heute.',
        style: TextStyle(color: Color(0xFF93A296), height: 1.4),
      ),
    );
  }
}

class _RecordingAction extends StatelessWidget {
  const _RecordingAction({
    required this.isRecording,
    required this.onPressed,
  });

  final bool isRecording;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isRecording ? const Color(0xFFB2CEB6) : const Color(0xFF111814),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color:
              isRecording ? const Color(0xFFB2CEB6) : const Color(0xFF1E2923),
        ),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: isRecording ? Colors.white : const Color(0xFF1B2A22),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                  color: isRecording
                      ? const Color(0xFFB2CEB6)
                      : const Color(0xFFB2CEB6),
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isRecording ? 'Aufnahme laeuft' : 'Per Sprache eintragen',
                      style: TextStyle(
                        color: isRecording
                            ? Colors.white
                            : const Color(0xFFE8EEE8),
                        fontWeight: FontWeight.w800,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      isRecording
                          ? 'Tippe zum Stoppen.'
                          : 'Gross tippen, sprechen, speichern.',
                      style: TextStyle(
                        color: isRecording
                            ? const Color(0xFFF3D6DC)
                            : const Color(0xFF93A296),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: isRecording ? Colors.white : const Color(0xFF93A296),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChoiceItem<T> {
  const ChoiceItem(this.value, this.icon, this.label);

  final T value;
  final IconData icon;
  final String label;
}

class _ChoiceRow<T> extends StatelessWidget {
  const _ChoiceRow({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final List<ChoiceItem<T>> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final item in items) ...[
          Expanded(
            child: _ChoiceButton<T>(
              item: item,
              selected: item.value == value,
              onPressed: () => onChanged(item.value),
            ),
          ),
          if (item != items.last) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class _ChoiceButton<T> extends StatelessWidget {
  const _ChoiceButton({
    required this.item,
    required this.selected,
    required this.onPressed,
  });

  final ChoiceItem<T> item;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final isSageChoice =
        item.value == Mood.good || item.value == SleepQuality.good;
    final accent =
        isSageChoice ? const Color(0xFFB2CEB6) : const Color(0xFFB2CEB6);
    final selectedFill =
        isSageChoice ? const Color(0xFF1B2A22) : const Color(0xFF1B2A22);

    return Material(
      color: selected ? selectedFill : const Color(0xFF111814),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: selected ? accent : const Color(0xFF1E2923),
          width: selected ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          height: 72,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                item.icon,
                size: 24,
                color: accent,
              ),
              const SizedBox(height: 6),
              Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFE8EEE8),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AudioList extends StatelessWidget {
  const _AudioList({required this.audioPaths});

  final List<String> audioPaths;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF111814),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1E2923)),
      ),
      child: Column(
        children: [
          for (var index = 0; index < audioPaths.length; index++)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.graphic_eq_rounded),
              title: Text('Aufnahme ${index + 1}'),
              subtitle: Text(
                audioPaths[index].split('/').last,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }
}

class _BackendNotice extends StatelessWidget {
  const _BackendNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF181C1A),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.cloud_upload_outlined,
            color: Color(0xFFB2CEB6),
            size: 20,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Transkription wird ueber ein Backend angebunden, damit kein API-Key in der App liegt.',
              style: TextStyle(
                color: Color(0xFFC2C8C0),
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AiDraftPreview extends StatelessWidget {
  const _AiDraftPreview({
    required this.text,
    required this.onDiscard,
    required this.onApply,
  });

  final String text;
  final VoidCallback onDiscard;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF1F171A),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF384B40)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'KI-Vorschau',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFB2CEB6),
                ),
          ),
          const SizedBox(height: 8),
          Text(text),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onDiscard,
                  child: const Text('Verwerfen'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: onApply,
                  child: const Text('Uebernehmen'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
