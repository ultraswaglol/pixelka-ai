import 'package:ai_chat/src/data/services/notification_service.dart';
import 'package:ai_chat/src/data/services/organizer_service.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:ai_chat/src/widgets/responsive_center.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

class OrganizerPage extends StatefulWidget {
  final int initialTab;

  const OrganizerPage({super.key, this.initialTab = 0});

  @override
  State<OrganizerPage> createState() => _OrganizerPageState();
}

class _OrganizerPageState extends State<OrganizerPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _service = OrganizerService();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isEnglish = Localizations.localeOf(context).languageCode == 'en';
    final activeTabColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;
    final indicatorColor =
        isDark ? ObsidianColors.primaryGradTop : ObsidianColors.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEnglish ? 'My Organizer' : 'Мои дела',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TabBar(
                controller: _tabController,
                indicatorColor: indicatorColor,
                indicatorWeight: 2.2,
                dividerColor: Colors.transparent,
                labelColor: activeTabColor,
                unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.8,
                ),
                tabs: [
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.checklist_rounded, size: 18),
                        const SizedBox(width: 7),
                        Text(isEnglish ? 'Lists' : 'Списки'),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.notifications_active_outlined,
                            size: 18),
                        const SizedBox(width: 7),
                        Text(isEnglish ? 'Reminders' : 'Напоминания'),
                      ],
                    ),
                  ),
                ],
              ),
              Container(
                height: 1,
                color:
                    isDark ? const Color(0x1AFFFFFF) : const Color(0x1418182A),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: ResponsiveCenter(
          child: TabBarView(
            controller: _tabController,
            children: [
              _ListsTab(service: _service),
              _RemindersTab(service: _service),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// TAB 1: СПИСКИ (Покупки, Дела и пользовательские списки)
// ============================================================================

class _ListsTab extends StatefulWidget {
  final OrganizerService service;

  const _ListsTab({required this.service});

  @override
  State<_ListsTab> createState() => _ListsTabState();
}

class _ListsTabState extends State<_ListsTab>
    with AutomaticKeepAliveClientMixin {
  static const List<String> _defaultLists = ['покупки', 'дела'];

  final TextEditingController _addController = TextEditingController();
  List<String> _listNames = List<String>.from(_defaultLists);
  Map<String, int> _activeCounts = {};
  String _selectedList = 'покупки';
  List<SmartListItem> _items = [];
  bool _isLoading = true;
  bool _isAdding = false;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _addController.dispose();
    super.dispose();
  }

  String _capitalize(String s) {
    if (s.isEmpty) return s;
    return s[0].toUpperCase() + s.substring(1);
  }

  Future<void> _loadAll() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final summaries = await widget.service.fetchListNames();
      final names = <String>[..._defaultLists];
      final counts = <String, int>{};
      for (final s in summaries) {
        counts[s.name] = s.active;
        if (!names.contains(s.name)) {
          names.add(s.name);
        }
      }
      final items = await widget.service.fetchListItems(_selectedList);
      counts[_selectedList] = items.where((e) => !e.done).length;
      if (!mounted) return;
      setState(() {
        _listNames = names;
        _activeCounts = counts;
        _items = items;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _selectList(String name) async {
    setState(() {
      _selectedList = name;
      _isLoading = true;
      _error = null;
    });
    try {
      final items = await widget.service.fetchListItems(name);
      if (!mounted) return;
      setState(() {
        _items = items;
        _activeCounts[name] = items.where((e) => !e.done).length;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _addItem() async {
    final raw = _addController.text.trim();
    if (raw.isEmpty || _isAdding) return;

    final parts = raw
        .split(RegExp(r'[,;\n]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return;

    setState(() => _isAdding = true);
    try {
      final items = await widget.service.addListItems(_selectedList, parts);
      _addController.clear();
      if (!mounted) return;
      setState(() {
        _items = items;
        _activeCounts[_selectedList] = items.where((e) => !e.done).length;
        _isAdding = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isAdding = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _toggleItem(SmartListItem item) async {
    setState(() {
      _items = _items
          .map((e) => e.id == item.id ? e.copyWith(done: !e.done) : e)
          .toList();
      _activeCounts[_selectedList] = _items.where((e) => !e.done).length;
    });
    try {
      final updated =
          await widget.service.toggleListItem(_selectedList, item.id);
      if (!mounted) return;
      setState(() {
        _items = updated;
        _activeCounts[_selectedList] = updated.where((e) => !e.done).length;
      });
    } catch (_) {
      _selectList(_selectedList);
    }
  }

  Future<void> _removeItem(SmartListItem item) async {
    setState(() {
      _items = _items.where((e) => e.id != item.id).toList();
      _activeCounts[_selectedList] = _items.where((e) => !e.done).length;
    });
    try {
      final updated =
          await widget.service.removeListItem(_selectedList, item.id);
      if (!mounted) return;
      setState(() {
        _items = updated;
        _activeCounts[_selectedList] = updated.where((e) => !e.done).length;
      });
    } catch (_) {
      _selectList(_selectedList);
    }
  }

  Future<void> _clearDone() async {
    try {
      final updated = await widget.service.clearDoneItems(_selectedList);
      if (!mounted) return;
      setState(() {
        _items = updated;
        _activeCounts[_selectedList] = updated.where((e) => !e.done).length;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _showNewListDialog() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новый список'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Например: В поездку, Дом, Машина',
          ),
          onSubmitted: (v) {
            if (v.trim().isNotEmpty) Navigator.pop(ctx, v.trim().toLowerCase());
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              final v = ctrl.text.trim().toLowerCase();
              if (v.isEmpty) return;
              Navigator.pop(ctx, v);
            },
            child: const Text('Создать'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name == null || name.isEmpty) return;
    if (!_listNames.contains(name)) {
      setState(() => _listNames.add(name));
    }
    await _selectList(name);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasDone = _items.any((e) => e.done);

    return Column(
      children: [
        // Выбор списка
        SizedBox(
          height: 54,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            children: [
              ..._listNames.map((name) {
                final selected = name == _selectedList;
                final activeCount = _activeCounts[name] ?? 0;
                final label = activeCount > 0
                    ? '${_capitalize(name)} ($activeCount)'
                    : _capitalize(name);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () => _selectList(name),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        color: selected
                            ? (isDark
                                ? null
                                : ObsidianColors.primary.withAlpha(23))
                            : (isDark ? Colors.black : Colors.white),
                        gradient: (selected && isDark)
                            ? const LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x2E7C4DFF),
                                  Color(0x0A7C4DFF),
                                  Color(0xFF000000),
                                ],
                              )
                            : null,
                        border: Border.all(
                          color: selected
                              ? (isDark
                                  ? ObsidianColors.lavender.withAlpha(190)
                                  : ObsidianColors.primary.withAlpha(175))
                              : (isDark
                                  ? const Color(0x29FFFFFF)
                                  : const Color(0x2418182A)),
                          width: selected ? 1.15 : 1.0,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected
                              ? (isDark
                                  ? Colors.white
                                  : ObsidianColors.primaryDeep)
                              : (isDark
                                  ? const Color(0xFF9E9EAE)
                                  : const Color(0xFF5C5C70)),
                        ),
                      ),
                    ),
                  ),
                );
              }),
              GestureDetector(
                onTap: _showNewListDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    color: isDark ? Colors.black : Colors.white,
                    border: Border.all(
                      color: isDark
                          ? const Color(0x29FFFFFF)
                          : const Color(0x2418182A),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.add_rounded,
                        size: 16,
                        color: isDark
                            ? const Color(0xFF9E9EAE)
                            : const Color(0xFF5C5C70),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Новый',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isDark
                              ? const Color(0xFF9E9EAE)
                              : const Color(0xFF5C5C70),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),

        // Быстрое добавление пункта
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _addController,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _addItem(),
                  decoration: InputDecoration(
                    hintText: 'Добавить в «${_capitalize(_selectedList)}»...',
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 42,
                height: 42,
                child: ObsidianPrimaryButton(
                  onPressed: _isAdding ? null : _addItem,
                  padding: EdgeInsets.zero,
                  borderRadius: BorderRadius.circular(999),
                  child: _isAdding
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.add_rounded, size: 22),
                ),
              ),
            ],
          ),
        ),

        // Содержимое списка
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadAll,
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : _error != null
                    ? _ErrorView(message: _error!, onRetry: _loadAll)
                    : _items.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.all(24),
                            children: [
                              const SizedBox(height: 36),
                              Icon(
                                Icons.shopping_basket_outlined,
                                size: 46,
                                color: theme.colorScheme.onSurfaceVariant
                                    .withAlpha(140),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Список «${_capitalize(_selectedList)}» пока пуст',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Добавьте пункты сверху или просто скажите в чате:\n«Добавь в покупки молоко, хлеб и яйца»',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                  fontSize: 13.5,
                                ),
                              ),
                            ],
                          )
                        : ListView.builder(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                            itemCount: _items.length + (hasDone ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (hasDone && index == _items.length) {
                                return Padding(
                                  padding: const EdgeInsets.only(top: 10),
                                  child: OutlinedButton.icon(
                                    onPressed: _clearDone,
                                    icon: const Icon(
                                      Icons.cleaning_services_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('Убрать выполненные'),
                                  ),
                                );
                              }
                              final item = _items[index];
                              return ObsidianSurface(
                                variant: ObsidianVariant.neutral,
                                borderRadius: BorderRadius.circular(16),
                                margin: const EdgeInsets.only(bottom: 8),
                                opacity: item.done ? 0.58 : 1.0,
                                child: ListTile(
                                  dense: true,
                                  visualDensity:
                                      const VisualDensity(vertical: -2),
                                  contentPadding: const EdgeInsets.only(
                                    left: 6,
                                    right: 4,
                                    top: 1,
                                    bottom: 1,
                                  ),
                                  leading: Checkbox(
                                    value: item.done,
                                    activeColor: theme.colorScheme.primary,
                                    side: BorderSide(
                                      color: isDark
                                          ? const Color(0x7AFFFFFF)
                                          : const Color(0x5718182A),
                                      width: 1.6,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(5),
                                    ),
                                    onChanged: (_) => _toggleItem(item),
                                  ),
                                  title: Text(
                                    item.text,
                                    style: theme.textTheme.bodyLarge?.copyWith(
                                      decoration: item.done
                                          ? TextDecoration.lineThrough
                                          : null,
                                      color: item.done
                                          ? theme.colorScheme.onSurfaceVariant
                                          : theme.colorScheme.onSurface,
                                    ),
                                  ),
                                  trailing: IconButton(
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                      color: isDark
                                          ? const Color(0xFF6E6E7C)
                                          : const Color(0xFF9696A8),
                                    ),
                                    tooltip: 'Удалить',
                                    onPressed: () => _removeItem(item),
                                  ),
                                  onTap: () => _toggleItem(item),
                                ),
                              );
                            },
                          ),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// TAB 2: НАПОМИНАНИЯ (с реальными локальными уведомлениями Android)
// ============================================================================

class _RemindersTab extends StatefulWidget {
  final OrganizerService service;

  const _RemindersTab({required this.service});

  @override
  State<_RemindersTab> createState() => _RemindersTabState();
}

class _RemindersTabState extends State<_RemindersTab>
    with AutomaticKeepAliveClientMixin {
  List<ReminderItem> _reminders = [];
  bool _isLoading = true;
  bool _notificationsEnabled = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final enabled = await NotificationService().areNotificationsEnabled();
      final list = await widget.service.fetchReminders(syncLocal: true);
      if (!mounted) return;
      setState(() {
        _notificationsEnabled = enabled;
        _reminders = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  String _formatReminderTime(DateTime? dt) {
    if (dt == null) return 'Время не указано';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(dt.year, dt.month, dt.day);
    final diffDays = targetDay.difference(today).inDays;
    final hm = DateFormat('HH:mm').format(dt);
    if (diffDays == 0) return 'Сегодня в $hm';
    if (diffDays == 1) return 'Завтра в $hm';
    if (diffDays == -1) return 'Вчера в $hm';
    return DateFormat('d MMM в HH:mm', 'ru').format(dt);
  }

  String _formatRecurrence(String? rule) {
    final r = (rule ?? '').trim().toLowerCase();
    if (r.isEmpty) return '';
    if (r.contains('daily') || r.contains('ежеднев')) return 'Каждый день';
    if (r.contains('weekly') || r.contains('еженед')) return 'Каждую неделю';
    if (r.contains('monthly') || r.contains('ежемесяч')) return 'Каждый месяц';
    return rule!;
  }

  Future<void> _showCreateReminderDialog() async {
    final textCtrl = TextEditingController();
    var selectedDateTime = DateTime.now().add(const Duration(hours: 1));
    String recurrence = '';

    final result = await showDialog<
        ({String text, DateTime whenLocal, String recurrence})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Новое напоминание'),
          content: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: textCtrl,
                  autofocus: true,
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'О чём напомнить?',
                    hintText: 'Например: Записаться на мойку',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Быстрый выбор времени',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ActionChip(
                      label: const Text('+15 мин'),
                      onPressed: () => setDialogState(() {
                        selectedDateTime =
                            DateTime.now().add(const Duration(minutes: 15));
                      }),
                    ),
                    ActionChip(
                      label: const Text('+1 час'),
                      onPressed: () => setDialogState(() {
                        selectedDateTime =
                            DateTime.now().add(const Duration(hours: 1));
                      }),
                    ),
                    ActionChip(
                      label: const Text('Завтра 9:00'),
                      onPressed: () => setDialogState(() {
                        final t = DateTime.now().add(const Duration(days: 1));
                        selectedDateTime =
                            DateTime(t.year, t.month, t.day, 9, 0);
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.schedule_rounded, size: 18),
                  label: Text(_formatReminderTime(selectedDateTime)),
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: ctx,
                      initialDate: selectedDateTime,
                      firstDate: DateTime.now(),
                      lastDate:
                          DateTime.now().add(const Duration(days: 365 * 2)),
                    );
                    if (date == null || !ctx.mounted) return;
                    final time = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(selectedDateTime),
                    );
                    if (time == null) return;
                    setDialogState(() {
                      selectedDateTime = DateTime(
                        date.year,
                        date.month,
                        date.day,
                        time.hour,
                        time.minute,
                      );
                    });
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: recurrence,
                  decoration: const InputDecoration(
                    labelText: 'Повтор',
                  ),
                  items: const [
                    DropdownMenuItem(value: '', child: Text('Один раз')),
                    DropdownMenuItem(value: 'daily', child: Text('Каждый день')),
                    DropdownMenuItem(
                        value: 'weekly', child: Text('Каждую неделю')),
                    DropdownMenuItem(
                        value: 'monthly', child: Text('Каждый месяц')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => recurrence = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Отмена'),
            ),
            FilledButton(
              onPressed: () {
                final txt = textCtrl.text.trim();
                if (txt.isEmpty) return;
                Navigator.pop(
                  ctx,
                  (
                    text: txt,
                    whenLocal: selectedDateTime,
                    recurrence: recurrence,
                  ),
                );
              },
              child: const Text('Сохранить'),
            ),
          ],
        ),
      ),
    );

    textCtrl.dispose();
    if (result == null) return;

    try {
      await widget.service.createReminder(
        text: result.text,
        whenLocal: result.whenLocal,
        recurrence: result.recurrence.isEmpty ? null : result.recurrence,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Уведомление поставлено: ${_formatReminderTime(result.whenLocal)}',
          ),
        ),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  Future<void> _deleteReminder(ReminderItem item) async {
    setState(() {
      _reminders = _reminders.where((r) => r.id != item.id).toList();
    });
    try {
      await widget.service.deleteReminder(item.id);
    } catch (e) {
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final now = DateTime.now();
    final timeAccentColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: ObsidianPrimaryButton(
        onPressed: _showCreateReminderDialog,
        borderRadius: BorderRadius.circular(999),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_alert_rounded, size: 19),
            SizedBox(width: 8),
            Text(
              'Напоминание',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          if (!_notificationsEnabled)
            Container(
              margin: const EdgeInsets.fromLTRB(14, 10, 14, 4),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.amber.withAlpha(isDark ? 36 : 55),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.amber.withAlpha(150)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.notifications_off_outlined,
                      color: Colors.amber),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Разрешите уведомления, чтобы напоминания приходили на телефон.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      final ok =
                          await NotificationService().requestPermissions();
                      if (mounted) {
                        setState(() => _notificationsEnabled = ok);
                      }
                    },
                    child: const Text('Включить'),
                  ),
                ],
              ),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : _error != null
                      ? _ErrorView(message: _error!, onRetry: _load)
                      : _reminders.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(24),
                              children: [
                                const SizedBox(height: 36),
                                Icon(
                                  Icons.notifications_none_rounded,
                                  size: 46,
                                  color: theme.colorScheme.onSurfaceVariant
                                      .withAlpha(140),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Активных напоминаний нет',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Создайте напоминание кнопкой ниже или скажите Пиксельке:\n«Напомни завтра в 10 утра позвонить в сервис»',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ],
                            )
                          : ListView.builder(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding:
                                  const EdgeInsets.fromLTRB(14, 10, 14, 90),
                              itemCount: _reminders.length,
                              itemBuilder: (context, index) {
                                final item = _reminders[index];
                                final isPast = item.nextOccurrenceLocal !=
                                        null &&
                                    item.nextOccurrenceLocal!.isBefore(now) &&
                                    !item.isRecurring;
                                final recText =
                                    _formatRecurrence(item.recurrenceRule);

                                final isAccentCard =
                                    !isPast && item.isRecurring;

                                return ObsidianSurface(
                                  variant: isAccentCard
                                      ? ObsidianVariant.accent
                                      : ObsidianVariant.neutral,
                                  borderRadius: BorderRadius.circular(16),
                                  margin: const EdgeInsets.only(bottom: 8),
                                  opacity: isPast ? 0.6 : 1.0,
                                  child: ListTile(
                                    dense: true,
                                    visualDensity:
                                        const VisualDensity(vertical: -1),
                                    contentPadding: const EdgeInsets.fromLTRB(
                                        12, 4, 6, 4),
                                    leading: Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isDark
                                            ? Colors.black
                                            : (isAccentCard
                                                ? ObsidianColors.primary
                                                    .withAlpha(24)
                                                : const Color(0xFFF3F4F9)),
                                        border: isDark
                                            ? Border.all(
                                                color: isAccentCard
                                                    ? ObsidianColors.lavender
                                                        .withAlpha(140)
                                                    : const Color(0x33FFFFFF),
                                              )
                                            : null,
                                      ),
                                      child: Icon(
                                        item.isRecurring
                                            ? Icons.repeat_rounded
                                            : Icons
                                                .notifications_active_outlined,
                                        size: 19,
                                        color: isPast
                                            ? theme.colorScheme.onSurfaceVariant
                                            : (isAccentCard
                                                ? timeAccentColor
                                                : (isDark
                                                    ? const Color(0xFFB4B4C2)
                                                    : const Color(0xFF5C5C70))),
                                      ),
                                    ),
                                    title: Text(
                                      item.text,
                                      style:
                                          theme.textTheme.bodyLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: isPast
                                            ? theme.colorScheme.onSurfaceVariant
                                            : theme.colorScheme.onSurface,
                                      ),
                                    ),
                                    subtitle: Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        [
                                          _formatReminderTime(
                                              item.nextOccurrenceLocal),
                                          if (recText.isNotEmpty) recText,
                                          if (isPast) 'Прошло',
                                        ].join(' • '),
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: isPast
                                              ? theme
                                                  .colorScheme.onSurfaceVariant
                                              : timeAccentColor,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    trailing: IconButton(
                                      icon: Icon(
                                        Icons.check_circle_outline_rounded,
                                        size: 22,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                      tooltip: 'Выполнено / удалить',
                                      onPressed: () => _deleteReminder(item),
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded,
                size: 40, color: theme.colorScheme.error),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Повторить'),
            ),
          ],
        ),
      ),
    );
  }
}
