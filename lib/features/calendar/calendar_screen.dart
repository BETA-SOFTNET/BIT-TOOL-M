import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/calendar_models.dart';
import '../../core/providers/calendar_provider.dart';

enum CreateItemTab { event, note, reminder }

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with WidgetsBindingObserver {
  String _selectedAppFilter = 'All Apps';
  final TextEditingController _searchController = TextEditingController();

  final List<String> _appFilters = [
    'All Apps',
    'Bit tool',
    'Cliks',
    'Cliks Business',
    'BNX Mail',
  ];

  static const List<String> _weekDays = [
    'SUN',
    'MON',
    'TUE',
    'WED',
    'THU',
    'FRI',
    'SAT',
  ];

  static const List<String> _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  static const List<String> _fullWeekDays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = context.read<CalendarProvider>();
      if (provider.status == CalendarStatus.initial) {
        provider.fetchInitialData();
      } else if (!provider.isLoading) {
        provider.fetchMonthEvents();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      final provider = context.read<CalendarProvider>();
      if (!provider.isLoading) {
        provider.fetchMonthEvents();
      }
    }
  }

  Color _parseColor(String? colorStr, [Color fallback = const Color(0xFF2563EB)]) {
    if (colorStr == null || colorStr.trim().isEmpty) return fallback;
    var hex = colorStr.replaceAll('#', '').trim();
    if (hex.length == 6) hex = 'FF$hex';
    final val = int.tryParse(hex, radix: 16);
    if (val != null) return Color(val);
    return fallback;
  }

  String _formatTime12h(TimeOfDay time) {
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    final hourStr = hour.toString().padLeft(2, '0');
    return '$hourStr:$minute $period';
  }

  String _formatDateOverviewTitle(DateTime date) {
    final dayName = _fullWeekDays[date.weekday - 1];
    final monthName = _months[date.month - 1];
    return '$dayName, ${date.day} $monthName ${date.year}';
  }

  // ==========================================
  // Dialog: Date Overview (Matching Image 5)
  // ==========================================

  void _showDateOverviewDialog(DateTime cellDate) {
    showDialog(
      context: context,
      builder: (overviewCtx) {
        return Consumer<CalendarProvider>(
          builder: (context, provider, _) {
            // Find events for this cell date
            final dayEvents = provider.events.where((e) {
              if (!e.matchesDate(cellDate)) return false;
              return e.matchesApp(_selectedAppFilter);
            }).toList();
            final cellDateStr = CalendarProvider.formatDate(cellDate);
            final isSelectedCell =
                CalendarProvider.formatDate(provider.selectedDate) == cellDateStr;
            final dayReminders = isSelectedCell
                ? provider.selectedDateReminders
                : const <CalendarReminder>[];
            final dayNotes = isSelectedCell
                ? provider.selectedDateNotes
                : const <CalendarDateNote>[];

            final dateFormatted = _formatDateOverviewTitle(cellDate);

            final isDark = Theme.of(context).brightness == Brightness.dark;
            final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
            final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
            final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

            return Dialog(
              backgroundColor: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: isDark ? BorderSide(color: borderColor) : BorderSide.none,
              ),
              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                      // Header: Date + Close Button
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              dateFormatted,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () => Navigator.pop(overviewCtx),
                            borderRadius: BorderRadius.circular(20),
                            child: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Section Header: EVENTS
                      Text(
                        dayEvents.isEmpty ? 'EVENTS' : 'EVENTS (${dayEvents.length})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 10),

                      // List of Events with Scroll Wrapper to prevent vertical overflow
                      if (dayEvents.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Text(
                            'No events scheduled for this day',
                            style: TextStyle(
                              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                              fontSize: 13,
                            ),
                          ),
                        )
                      else
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 240),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: dayEvents.map((e) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _buildAgendaEventItem(
                                    e,
                                    isDark,
                                    onTap: () {
                                      Navigator.pop(overviewCtx);
                                      _showEditEventDialog(e);
                                    },
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),

                      if (dayReminders.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          'REMINDERS (${dayReminders.length})',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...dayReminders.map(
                          (r) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _buildAgendaReminderItem(r, provider, isDark),
                          ),
                        ),
                      ],

                      if (dayNotes.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        Text(
                          'NOTES (${dayNotes.length})',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...dayNotes.map(
                          (n) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _buildAgendaNoteItem(n, provider, isDark),
                          ),
                        ),
                      ],

                      const SizedBox(height: 20),

                      // Add New Item Button
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text(
                            'Add New Item',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          onPressed: () {
                            Navigator.pop(overviewCtx);
                            _showCreateItemDialog(initialDate: cellDate);
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================
  // Dialog: Create New Item (Matching Images 1, 2, 3, 4)
  // ==========================================

  void _showCreateItemDialog({
    DateTime? initialDate,
    CreateItemTab initialTab = CreateItemTab.event,
  }) {
    final provider = context.read<CalendarProvider>();
    CreateItemTab activeTab = initialTab;

    final titleController = TextEditingController();
    final descController = TextEditingController();
    final contentController = TextEditingController();

    final DateTime eventDate = initialDate ?? provider.selectedDate;

    TimeOfDay startTime = const TimeOfDay(hour: 9, minute: 0); // 09:00 AM (Image 1)
    TimeOfDay endTime = const TimeOfDay(hour: 10, minute: 0); // 10:00 AM (Image 1)
    TimeOfDay reminderTime = const TimeOfDay(hour: 9, minute: 0); // 09:00 AM (Image 3)

    String? selectedCategoryId;
    bool isAddingCategory = false;
    final newCatNameController = TextEditingController();

    String repeatType = 'none';
    bool notifyByEmail = true;
    final notificationEmailController = TextEditingController(
      text: provider.authProvider?.user?.email ?? '',
    );
    String? emailValidationError;

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
            final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
            final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

            return Dialog(
              backgroundColor: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: isDark ? BorderSide(color: borderColor) : BorderSide.none,
              ),
              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header: Title + Close Button
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Create New Item',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                            ),
                            InkWell(
                              onTap: () => Navigator.pop(dialogCtx),
                              borderRadius: BorderRadius.circular(20),
                              child: const Padding(
                                padding: EdgeInsets.all(4.0),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Pill Segmented Tab Bar: Event | Note | Reminder
                        Container(
                          height: 44,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              _buildSegmentedTab(
                                label: 'Event',
                                isSelected: activeTab == CreateItemTab.event,
                                onTap: () => setDialogState(
                                  () => activeTab = CreateItemTab.event,
                                ),
                              ),
                              _buildSegmentedTab(
                                label: 'Note',
                                isSelected: activeTab == CreateItemTab.note,
                                onTap: () => setDialogState(
                                  () => activeTab = CreateItemTab.note,
                                ),
                              ),
                              _buildSegmentedTab(
                                label: 'Reminder',
                                isSelected: activeTab == CreateItemTab.reminder,
                                onTap: () => setDialogState(
                                  () => activeTab = CreateItemTab.reminder,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Title Field
                        const Text(
                          'Title',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: titleController,
                          decoration: InputDecoration(
                            hintText: '',
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFF2563EB)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Tab-Specific Content:
                        // ==========================================
                        // EVENT TAB (Image 1)
                        // ==========================================
                        if (activeTab == CreateItemTab.event) ...[
                          // Start Time and End Time Row
                          Row(
                            children: [
                              // Start Time
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Start Time',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF1E293B),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    InkWell(
                                      onTap: () async {
                                        final picked = await showTimePicker(
                                          context: context,
                                          initialTime: startTime,
                                        );
                                        if (picked != null) {
                                          setDialogState(() => startTime = picked);
                                        }
                                      },
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: const Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              _formatTime12h(startTime),
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: Color(0xFF1E293B),
                                              ),
                                            ),
                                            const Icon(
                                              Icons.access_time_rounded,
                                              size: 18,
                                              color: Color(0xFF64748B),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 14),

                              // End Time
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'End Time',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFF1E293B),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    InkWell(
                                      onTap: () async {
                                        final picked = await showTimePicker(
                                          context: context,
                                          initialTime: endTime,
                                        );
                                        if (picked != null) {
                                          setDialogState(() => endTime = picked);
                                        }
                                      },
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: const Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              _formatTime12h(endTime),
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: Color(0xFF1E293B),
                                              ),
                                            ),
                                            const Icon(
                                              Icons.access_time_rounded,
                                              size: 18,
                                              color: Color(0xFF64748B),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          // Category Selector (with manual typing support, no red options)
                          _buildCategorySelector(
                            provider: provider,
                            selectedCategoryId: selectedCategoryId,
                            isAddingCategory: isAddingCategory,
                            newCatNameController: newCatNameController,
                            onAddingCategoryChanged: (adding) {
                              setDialogState(() => isAddingCategory = adding);
                            },
                            onCategorySelected: (catId) {
                              setDialogState(() => selectedCategoryId = catId);
                            },
                          ),
                          const SizedBox(height: 16),

                          // Description Field
                          const Text(
                            'Description',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: descController,
                            maxLines: 4,
                            minLines: 3,
                            decoration: InputDecoration(
                              hintText: 'Add details...',
                              hintStyle: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 13,
                              ),
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFF2563EB)),
                              ),
                            ),
                          ),
                        ]
                        // ==========================================
                        // NOTE TAB (Image 2)
                        // ==========================================
                        else if (activeTab == CreateItemTab.note) ...[
                          _buildCategorySelector(
                            provider: provider,
                            selectedCategoryId: selectedCategoryId,
                            isAddingCategory: isAddingCategory,
                            newCatNameController: newCatNameController,
                            onAddingCategoryChanged: (adding) {
                              setDialogState(() => isAddingCategory = adding);
                            },
                            onCategorySelected: (catId) {
                              setDialogState(() => selectedCategoryId = catId);
                            },
                          ),
                          const SizedBox(height: 16),

                          const Text(
                            'Content',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: contentController,
                            maxLines: 5,
                            minLines: 4,
                            decoration: InputDecoration(
                              hintText: 'Write your note here...',
                              hintStyle: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 13,
                              ),
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFF2563EB)),
                              ),
                            ),
                          ),
                        ]
                        // ==========================================
                        // REMINDER TAB (with Repeat & Email Notification)
                        // ==========================================
                        else if (activeTab == CreateItemTab.reminder) ...[
                          // Reminder Time & Repeat Row
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Reminder Time',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? const Color(0xFFE2E8F0)
                                            : const Color(0xFF1E293B),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    InkWell(
                                      onTap: () async {
                                        final picked = await showTimePicker(
                                          context: context,
                                          initialTime: reminderTime,
                                        );
                                        if (picked != null) {
                                          setDialogState(
                                              () => reminderTime = picked);
                                        }
                                      },
                                      borderRadius: BorderRadius.circular(12),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 12,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? const Color(0xFF0F172A)
                                              : const Color(0xFFF8FAFC),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: isDark
                                                ? const Color(0xFF334155)
                                                : const Color(0xFFE2E8F0),
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                _formatTime12h(reminderTime),
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w500,
                                                  color: isDark
                                                      ? Colors.white
                                                      : const Color(0xFF1E293B),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            const Icon(
                                              Icons.access_time_rounded,
                                              size: 18,
                                              color: Color(0xFF64748B),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Repeat',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: isDark
                                            ? const Color(0xFFE2E8F0)
                                            : const Color(0xFF1E293B),
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Container(
                                      height: 44,
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 12),
                                      decoration: BoxDecoration(
                                        color: isDark
                                            ? const Color(0xFF0F172A)
                                            : const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: isDark
                                              ? const Color(0xFF334155)
                                              : const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      child: DropdownButtonHideUnderline(
                                        child: DropdownButton<String>(
                                          value: repeatType,
                                          isExpanded: true,
                                          dropdownColor: isDark
                                              ? const Color(0xFF1E293B)
                                              : Colors.white,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: isDark
                                                ? Colors.white
                                                : const Color(0xFF1E293B),
                                          ),
                                          icon: const Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 18,
                                            color: Color(0xFF64748B),
                                          ),
                                          items: const [
                                            DropdownMenuItem(
                                              value: 'none',
                                              child: Text('None'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'daily',
                                              child: Text('Daily'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'weekly',
                                              child: Text('Weekly'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'monthly',
                                              child: Text('Monthly'),
                                            ),
                                            DropdownMenuItem(
                                              value: 'yearly',
                                              child: Text('Yearly'),
                                            ),
                                          ],
                                          onChanged: (val) {
                                            if (val != null) {
                                              setDialogState(
                                                  () => repeatType = val);
                                            }
                                          },
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),

                          _buildCategorySelector(
                            provider: provider,
                            selectedCategoryId: selectedCategoryId,
                            isAddingCategory: isAddingCategory,
                            newCatNameController: newCatNameController,
                            onAddingCategoryChanged: (adding) {
                              setDialogState(() => isAddingCategory = adding);
                            },
                            onCategorySelected: (catId) {
                              setDialogState(() => selectedCategoryId = catId);
                            },
                          ),
                          const SizedBox(height: 16),

                          // Email Notification Toggle + Recipient Email
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: isDark
                                    ? const Color(0xFF334155)
                                    : const Color(0xFFE2E8F0),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF2563EB)
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(
                                        Icons.mail_outline_rounded,
                                        size: 16,
                                        color: Color(0xFF2563EB),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Email Notification',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? Colors.white
                                                  : const Color(0xFF1E293B),
                                            ),
                                          ),
                                          Text(
                                            'Send reminder email at scheduled time',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isDark
                                                  ? const Color(0xFF94A3B8)
                                                  : const Color(0xFF64748B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: notifyByEmail,
                                      activeTrackColor:
                                          const Color(0xFF2563EB),
                                      onChanged: (val) {
                                        setDialogState(() {
                                          notifyByEmail = val;
                                          emailValidationError = null;
                                        });
                                      },
                                    ),
                                  ],
                                ),
                                if (notifyByEmail) ...[
                                  const SizedBox(height: 10),
                                  TextField(
                                    controller: notificationEmailController,
                                    keyboardType: TextInputType.emailAddress,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                    ),
                                    onChanged: (_) {
                                      if (emailValidationError != null) {
                                        setDialogState(
                                            () => emailValidationError = null);
                                      }
                                    },
                                    decoration: InputDecoration(
                                      labelText: 'Notification Email',
                                      labelStyle: TextStyle(
                                        fontSize: 12,
                                        color: isDark
                                            ? const Color(0xFF94A3B8)
                                            : const Color(0xFF64748B),
                                      ),
                                      hintText: 'you@bnxmail.com',
                                      hintStyle: const TextStyle(
                                        color: Color(0xFF94A3B8),
                                        fontSize: 13,
                                      ),
                                      errorText: emailValidationError,
                                      filled: true,
                                      fillColor: isDark
                                          ? const Color(0xFF1E293B)
                                          : Colors.white,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide(
                                          color: isDark
                                              ? const Color(0xFF334155)
                                              : const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      enabledBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: BorderSide(
                                          color: isDark
                                              ? const Color(0xFF334155)
                                              : const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      focusedBorder: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(10),
                                        borderSide: const BorderSide(
                                          color: Color(0xFF2563EB),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          Text(
                            'Description',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: isDark
                                  ? const Color(0xFFE2E8F0)
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextField(
                            controller: descController,
                            maxLines: 3,
                            minLines: 2,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF1E293B),
                            ),
                            decoration: InputDecoration(
                              hintText: 'Add details...',
                              hintStyle: const TextStyle(
                                color: Color(0xFF94A3B8),
                                fontSize: 13,
                              ),
                              filled: true,
                              fillColor: isDark
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFE2E8F0),
                                ),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Color(0xFF2563EB),
                                ),
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 24),

                        // Bottom Actions: Cancel & Save
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.pop(dialogCtx),
                              child: const Text(
                                'Cancel',
                                style: TextStyle(
                                  color: Color(0xFF475569),
                                  fontWeight: FontWeight.w500,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: () async {
                                if (titleController.text.trim().isEmpty) return;

                                try {
                                  if (activeTab == CreateItemTab.event) {
                                    String catId = selectedCategoryId ?? '';
                                    if (isAddingCategory &&
                                        newCatNameController.text.trim().isNotEmpty) {
                                      final createdCat =
                                          await provider.createCategory(
                                        name: newCatNameController.text.trim(),
                                        color: '#2563EB',
                                      );
                                      catId = createdCat.id;
                                    } else if (catId.isEmpty) {
                                      final validCats = provider.categories
                                          .where((c) =>
                                              c.name.trim().toLowerCase() != 'red')
                                          .toList();
                                      if (validCats.isEmpty) {
                                        final createdCat =
                                            await provider.createCategory(
                                          name: 'General',
                                          color: '#3B82F6',
                                        );
                                        catId = createdCat.id;
                                      } else {
                                        catId = validCats.first.id;
                                      }
                                    }

                                    final startDt = DateTime(
                                      eventDate.year,
                                      eventDate.month,
                                      eventDate.day,
                                      startTime.hour,
                                      startTime.minute,
                                    );
                                    final endDt = DateTime(
                                      eventDate.year,
                                      eventDate.month,
                                      eventDate.day,
                                      endTime.hour,
                                      endTime.minute,
                                    );

                                    await provider.createEvent(
                                      title: titleController.text.trim(),
                                      description: descController.text.trim(),
                                      categoryId: catId,
                                      startTime: startDt,
                                      endTime: endDt,
                                    );
                                  } else if (activeTab == CreateItemTab.note) {
                                    final targetDateStr =
                                        CalendarProvider.formatDate(eventDate);
                                    if (targetDateStr !=
                                        CalendarProvider.formatDate(
                                          provider.selectedDate,
                                        )) {
                                      await provider.selectDate(eventDate);
                                    }
                                    await provider.createDateNote(
                                      title: titleController.text.trim(),
                                      date: targetDateStr,
                                      content: contentController.text.trim(),
                                    );
                                  } else if (activeTab ==
                                      CreateItemTab.reminder) {
                                    final notifyEmail =
                                        notificationEmailController.text.trim();
                                    if (notifyByEmail &&
                                        (notifyEmail.isEmpty ||
                                            !notifyEmail.contains('@'))) {
                                      setDialogState(() {
                                        emailValidationError =
                                            'Enter a valid email address';
                                      });
                                      return;
                                    }

                                    String? catId = selectedCategoryId;
                                    if (isAddingCategory &&
                                        newCatNameController.text
                                            .trim()
                                            .isNotEmpty) {
                                      final createdCat =
                                          await provider.createCategory(
                                        name: newCatNameController.text.trim(),
                                        color: '#2563EB',
                                      );
                                      catId = createdCat.id;
                                    }

                                    final targetDateStr =
                                        CalendarProvider.formatDate(eventDate);
                                    if (targetDateStr !=
                                        CalendarProvider.formatDate(
                                          provider.selectedDate,
                                        )) {
                                      await provider.selectDate(eventDate);
                                    }
                                    final timeStr =
                                        '${reminderTime.hour.toString().padLeft(2, '0')}:${reminderTime.minute.toString().padLeft(2, '0')}';
                                    final scheduledUtcIso = DateTime(
                                      eventDate.year,
                                      eventDate.month,
                                      eventDate.day,
                                      reminderTime.hour,
                                      reminderTime.minute,
                                    ).toUtc().toIso8601String();

                                    await provider.createReminder(
                                      title: titleController.text.trim(),
                                      date: scheduledUtcIso,
                                      time: timeStr,
                                      description: descController.text.trim(),
                                      repeatType: repeatType,
                                      categoryId: (catId != null &&
                                              catId.trim().isNotEmpty)
                                          ? catId.trim()
                                          : null,
                                      notificationType:
                                          notifyByEmail ? 'email' : 'none',
                                      notificationEmail:
                                          notifyByEmail ? notifyEmail : null,
                                    );
                                  }

                                  if (dialogCtx.mounted) {
                                    Navigator.pop(dialogCtx);
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Failed: $e')),
                                    );
                                  }
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2563EB),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                              ),
                              child: Text(
                                activeTab == CreateItemTab.event
                                    ? 'Save event'
                                    : activeTab == CreateItemTab.note
                                        ? 'Save note'
                                        : 'Save reminder',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================
  // Dialog: Edit Event
  // ==========================================

  void _showEditEventDialog(CalendarEvent event) {
    final provider = context.read<CalendarProvider>();
    final titleController = TextEditingController(text: event.title);
    final descController = TextEditingController(text: event.description);
    final locController = TextEditingController(text: event.location);

    TimeOfDay startTime = TimeOfDay(
      hour: event.startTime.hour,
      minute: event.startTime.minute,
    );
    TimeOfDay endTime = TimeOfDay(
      hour: event.endTime.hour,
      minute: event.endTime.minute,
    );

    String? selectedCategoryId =
        event.categoryId != null && event.categoryId!.isNotEmpty
            ? event.categoryId
            : null;
    bool isAddingCategory = false;
    final newCatNameController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
            final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
            final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

            return Dialog(
              backgroundColor: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: isDark ? BorderSide(color: borderColor) : BorderSide.none,
              ),
              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Edit Event',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: textColor,
                              ),
                            ),
                            InkWell(
                              onTap: () => Navigator.pop(dialogCtx),
                              borderRadius: BorderRadius.circular(20),
                              child: const Padding(
                                padding: EdgeInsets.all(4.0),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        const Text(
                          'Title',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: titleController,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFF2563EB)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Start Time',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: () async {
                                      final picked = await showTimePicker(
                                        context: context,
                                        initialTime: startTime,
                                      );
                                      if (picked != null) {
                                        setDialogState(() => startTime = picked);
                                      }
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            _formatTime12h(startTime),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xFF1E293B),
                                            ),
                                          ),
                                          const Icon(
                                            Icons.access_time_rounded,
                                            size: 18,
                                            color: Color(0xFF64748B),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'End Time',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF1E293B),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: () async {
                                      final picked = await showTimePicker(
                                        context: context,
                                        initialTime: endTime,
                                      );
                                      if (picked != null) {
                                        setDialogState(() => endTime = picked);
                                      }
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFF8FAFC),
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(
                                          color: const Color(0xFFE2E8F0),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            _formatTime12h(endTime),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xFF1E293B),
                                            ),
                                          ),
                                          const Icon(
                                            Icons.access_time_rounded,
                                            size: 18,
                                            color: Color(0xFF64748B),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        _buildCategorySelector(
                          provider: provider,
                          selectedCategoryId: selectedCategoryId,
                          isAddingCategory: isAddingCategory,
                          newCatNameController: newCatNameController,
                          onAddingCategoryChanged: (adding) {
                            setDialogState(() => isAddingCategory = adding);
                          },
                          onCategorySelected: (catId) {
                            setDialogState(() => selectedCategoryId = catId);
                          },
                        ),
                        const SizedBox(height: 16),

                        const Text(
                          'Description',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: descController,
                          maxLines: 4,
                          minLines: 3,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: const Color(0xFFF8FAFC),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFF2563EB)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),

                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            ElevatedButton(
                              onPressed: () async {
                                try {
                                  await provider.deleteEvent(event.id);
                                  if (dialogCtx.mounted) {
                                    Navigator.pop(dialogCtx);
                                  }
                                } catch (e) {
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('Failed to delete event: $e'),
                                      ),
                                    );
                                  }
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFFEF2F2),
                                foregroundColor: const Color(0xFFEF4444),
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                              ),
                              child: const Text(
                                'Delete',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialogCtx),
                                  child: const Text(
                                    'Cancel',
                                    style: TextStyle(
                                      color: Color(0xFF475569),
                                      fontWeight: FontWeight.w500,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: () async {
                                    if (titleController.text.trim().isEmpty) return;

                                    final startDt = DateTime(
                                      event.startTime.year,
                                      event.startTime.month,
                                      event.startTime.day,
                                      startTime.hour,
                                      startTime.minute,
                                    );
                                    final endDt = DateTime(
                                      event.startTime.year,
                                      event.startTime.month,
                                      event.startTime.day,
                                      endTime.hour,
                                      endTime.minute,
                                    );

                                    try {
                                      String? updateCatId = selectedCategoryId;
                                      if (isAddingCategory &&
                                          newCatNameController.text.trim().isNotEmpty) {
                                        final createdCat =
                                            await provider.createCategory(
                                          name: newCatNameController.text.trim(),
                                          color: '#2563EB',
                                        );
                                        updateCatId = createdCat.id;
                                      }
                                      await provider.updateEvent(
                                        event.id,
                                        title: titleController.text.trim(),
                                        description: descController.text.trim(),
                                        location: locController.text.trim(),
                                        categoryId: updateCatId,
                                        startTime: startDt,
                                        endTime: endDt,
                                      );
                                      if (dialogCtx.mounted) {
                                        Navigator.pop(dialogCtx);
                                      }
                                    } catch (e) {
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text('Failed: $e')),
                                        );
                                      }
                                    }
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF2563EB),
                                    foregroundColor: Colors.white,
                                    elevation: 0,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 12,
                                    ),
                                  ),
                                  child: const Text(
                                    'Save event',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ==========================================
  // Helper: Segmented Tab
  // ==========================================

  Widget _buildSegmentedTab({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: isSelected
                ? Border.all(color: const Color(0xFF2563EB), width: 1.5)
                : null,
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
              color: isSelected ? const Color(0xFF2563EB) : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================
  // Helper: Category Selector & Inline Creator (Images 1 & 4)
  // ==========================================

  Widget _buildCategorySelector({
    required CalendarProvider provider,
    required String? selectedCategoryId,
    required bool isAddingCategory,
    required TextEditingController newCatNameController,
    required ValueChanged<bool> onAddingCategoryChanged,
    required ValueChanged<String?> onCategorySelected,
  }) {
    // Filter out options like "red"
    final validCats = provider.categories
        .where((c) => c.name.trim().toLowerCase() != 'red')
        .toList();

    final selectedCat = validCats.cast<CalendarCategory?>().firstWhere(
          (c) => c?.id == selectedCategoryId,
          orElse: () => null,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.sell_outlined, size: 16, color: Color(0xFF64748B)),
            SizedBox(width: 6),
            Text(
              'Category (Optional)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF1E293B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),

        // Inline Category Creator Mode (Allows manual typing of category name without color picker or options like "red")
        if (isAddingCategory)
          Row(
            children: [
              // Category Name Input
              Expanded(
                child: TextField(
                  controller: newCatNameController,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    hintText: 'Enter category name...',
                    hintStyle: const TextStyle(
                      color: Color(0xFF94A3B8),
                      fontSize: 13,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Color(0xFF2563EB),
                        width: 1.5,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Color(0xFF2563EB),
                        width: 1.5,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Color(0xFF2563EB),
                        width: 2,
                      ),
                    ),
                  ),
                  onSubmitted: (val) async {
                    if (val.trim().isEmpty) return;
                    try {
                      final created = await provider.createCategory(
                        name: val.trim(),
                        color: '#2563EB',
                      );
                      onCategorySelected(created.id);
                      onAddingCategoryChanged(false);
                      newCatNameController.clear();
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Failed to add category: $e')),
                        );
                      }
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),

              // Add Button
              ElevatedButton(
                onPressed: () async {
                  if (newCatNameController.text.trim().isEmpty) return;
                  try {
                    final created = await provider.createCategory(
                      name: newCatNameController.text.trim(),
                      color: '#2563EB',
                    );
                    onCategorySelected(created.id);
                    onAddingCategoryChanged(false);
                    newCatNameController.clear();
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Failed to add category: $e')),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                ),
                child: const Text(
                  'Add',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 4),

              // Cancel Button (X)
              IconButton(
                icon: const Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: Color(0xFF94A3B8),
                ),
                onPressed: () {
                  onAddingCategoryChanged(false);
                  newCatNameController.clear();
                },
              ),
            ],
          )
        // Standard Dropdown Mode with "+ Add New Category" (Excludes any options like "red")
        else
          PopupMenuButton<String?>(
            tooltip: 'Select Category',
            offset: const Offset(0, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            color: Colors.white,
            elevation: 8,
            onSelected: (val) {
              if (val == '__ADD_NEW__') {
                onAddingCategoryChanged(true);
              } else {
                onCategorySelected(val);
              }
            },
            itemBuilder: (context) {
              return [
                // No Category option
                PopupMenuItem<String?>(
                  value: null,
                  child: Row(
                    children: [
                      if (selectedCategoryId == null)
                        const Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Color(0xFF0F172A),
                        )
                      else
                        const SizedBox(width: 16),
                      const SizedBox(width: 8),
                      const Text(
                        'No Category',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                    ],
                  ),
                ),

                // Existing Categories (excluding "red")
                ...validCats.map((cat) {
                  final isCurrent = cat.id == selectedCategoryId;
                  return PopupMenuItem<String?>(
                    value: cat.id,
                    child: Row(
                      children: [
                        if (isCurrent)
                          const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: Color(0xFF0F172A),
                          )
                        else
                          const SizedBox(width: 16),
                        const SizedBox(width: 8),
                        Container(
                          width: 10,
                          height: 10,
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: _parseColor(cat.color),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text(
                          cat.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                      ],
                    ),
                  );
                }),

                if (validCats.isNotEmpty)
                  const PopupMenuDivider(height: 1),

                // + Add New Category option (Image 1 blue action button)
                PopupMenuItem<String?>(
                  value: '__ADD_NEW__',
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2563EB),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.add_rounded, size: 16, color: Colors.white),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Add New Category',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ];
            },
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  if (selectedCat != null) ...[
                    Container(
                      width: 10,
                      height: 10,
                      margin: const EdgeInsets.only(right: 8),
                      decoration: BoxDecoration(
                        color: _parseColor(selectedCat.color),
                        shape: BoxShape.circle,
                      ),
                    ),
                    Text(
                      selectedCat.name,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ] else ...[
                    const Text(
                      'No Category',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF1E293B),
                      ),
                    ),
                  ],
                  const Spacer(),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: Color(0xFF64748B),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ==========================================
  // Main Screen Build Methods
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CalendarProvider>();
    final events = provider.events;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SingleChildScrollView(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).size.width < 900 ? 96 : 0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          _buildHeader(provider),
          const SizedBox(height: 20),

          // Search Results View (if active)
          if (provider.searchResults != null) ...[
            _buildSearchResultsCard(provider),
            const SizedBox(height: 20),
          ],

          // Error State with Retry
          if (provider.hasError && events.isEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Color(0xFFDC2626)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      provider.errorMessage ?? 'Failed to load calendar events',
                      style: const TextStyle(
                        color: Color(0xFFB91C1C),
                        fontSize: 13,
                      ),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => provider.fetchInitialData(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),

          // Main Calendar Card
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                _buildWeekdayHeader(isDark),
                if (provider.isLoading && events.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else
                  _buildMonthDaysGrid(events, provider, isDark),
              ],
            ),
          ),
          if (MediaQuery.of(context).size.width < 700) ...[
            const SizedBox(height: 16),
            _buildMobileAgendaCard(provider, isDark),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildHeader(CalendarProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isCompact = constraints.maxWidth < 1150;
        final bool isMobile = constraints.maxWidth < 900;

        return isCompact
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isMobile) ...[
                    _buildHeaderTitle(isDark),
                    const SizedBox(height: 12),
                  ],
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: _buildHeaderControls(provider, isDark),
                  ),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildHeaderTitle(isDark),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(children: _buildHeaderControls(provider, isDark)),
                      ),
                    ),
                  ),
                ],
              );
      },
    );
  }

  Widget _buildHeaderTitle(bool isDark) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E3A8A).withValues(alpha: 0.35)
                : const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.calendar_today_rounded,
            color: Color(0xFF2563EB),
            size: 22,
          ),
        ),
        const SizedBox(width: 14),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Calendar',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Manage your events, notes, and reminders',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildHeaderControls(CalendarProvider provider, bool isDark) {
    final controlBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final controlBorder = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textCol = isDark ? Colors.white : const Color(0xFF0F172A);

    return [
      // All Apps Filter Dropdown
      Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: controlBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: controlBorder),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            dropdownColor: controlBg,
            value: _selectedAppFilter,
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
            items: _appFilters.map((app) {
              return DropdownMenuItem(
                value: app,
                child: Text(
                  app,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
                  ),
                ),
              );
            }).toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() => _selectedAppFilter = val);
              }
            },
          ),
        ),
      ),
      const SizedBox(width: 8),

      // Search everything... pill
      Container(
        width: 170,
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: controlBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: controlBorder),
        ),
        child: Row(
          children: [
            Icon(
              Icons.search_rounded,
              size: 18,
              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search everything...',
                  isDense: true,
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintStyle: TextStyle(
                    fontSize: 12,
                    color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  ),
                ),
                style: TextStyle(fontSize: 12, color: textCol),
                onChanged: (val) {
                  provider.searchCalendar(val);
                },
              ),
            ),
            if (_searchController.text.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _searchController.clear();
                  provider.clearSearch();
                },
                child: Icon(Icons.close, size: 14, color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
              ),
          ],
        ),
      ),
      const SizedBox(width: 8),

      // Explicit Refresh Button
      Tooltip(
        message: 'Refresh calendar',
        child: InkWell(
          onTap: () => provider.refresh(),
          borderRadius: BorderRadius.circular(20),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: controlBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: controlBorder),
            ),
            child: provider.isLoading
                ? const Center(
                    child: SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : Icon(
                    Icons.refresh_rounded,
                    size: 18,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
          ),
        ),
      ),
      const SizedBox(width: 8),

      // Month Navigator Pill (< October 2026 >)
      Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: controlBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: controlBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              onTap: provider.previousMonth,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(4.0),
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: 20,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                '${_months[provider.currentMonth.month - 1]} ${provider.currentMonth.year}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: textCol,
                ),
              ),
            ),
            InkWell(
              onTap: provider.nextMonth,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.all(4.0),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(width: 8),

      // Today Button Pill
      InkWell(
        onTap: provider.goToToday,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF1E3A8A).withValues(alpha: 0.4)
                : const Color(0xFFEFF6FF),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark
                  ? const Color(0xFF2563EB).withValues(alpha: 0.5)
                  : const Color(0xFFBFDBFE),
            ),
          ),
          child: const Text(
            'Today',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Color(0xFF2563EB),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _buildWeekdayHeader(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
            width: 1,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: _weekDays.map((day) {
          return Expanded(
            child: Text(
              day,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                letterSpacing: 0.5,
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildMonthDaysGrid(
    List<CalendarEvent> allEvents,
    CalendarProvider provider,
    bool isDark,
  ) {
    final year = provider.currentMonth.year;
    final month = provider.currentMonth.month;

    final firstDayWeekday = DateTime(year, month, 1).weekday % 7;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final totalGridCells = ((firstDayWeekday + daysInMonth + 6) ~/ 7) * 7;

    final monthLeaves = HolidayHelper.getLeavesForMonth(year, month);
    final now = DateTime.now();
    final bool isCompact = MediaQuery.of(context).size.width < 700;

    return Table(
      border: TableBorder.symmetric(
        inside: BorderSide(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
          width: 1,
        ),
      ),
      children: List.generate(totalGridCells ~/ 7, (weekIndex) {
        return TableRow(
          children: List.generate(7, (colIndex) {
            final cellIndex = weekIndex * 7 + colIndex;
            final dayNumber = cellIndex - firstDayWeekday + 1;

            if (dayNumber < 1 || dayNumber > daysInMonth) {
              return Container(
                height: isCompact ? 56 : 110,
                color: isDark ? const Color(0xFF0F172A) : const Color(0xFFFAFAFA),
              );
            }

            final cellDate = DateTime(year, month, dayNumber);
            final isToday = cellDate.year == now.year &&
                cellDate.month == now.month &&
                cellDate.day == now.day;
            final isSelected = cellDate.year == provider.selectedDate.year &&
                cellDate.month == provider.selectedDate.month &&
                cellDate.day == provider.selectedDate.day;

            final dayEvents = allEvents.where((e) {
              if (!e.matchesDay(year, month, dayNumber)) return false;
              return e.matchesApp(_selectedAppFilter);
            }).toList();

            final dayLeaves = monthLeaves
                .where((h) => h.date.day == dayNumber)
                .toList();

            return InkWell(
              onTap: () {
                provider.selectDate(cellDate);
                provider.fetchSelectedDateItems(cellDate);
                _showDateOverviewDialog(cellDate);
              },
              child: Container(
                height: isCompact ? 56 : 110,
                padding: isCompact
                    ? const EdgeInsets.symmetric(horizontal: 2, vertical: 4)
                    : const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: isCompact
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (isToday)
                            Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: Color(0xFF2563EB),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '$dayNumber',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            )
                          else if (isSelected)
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '$dayNumber',
                                style: TextStyle(
                                  color: isDark ? Colors.white : const Color(0xFF334155),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            )
                          else
                            Text(
                              '$dayNumber',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
                              ),
                            ),
                          const SizedBox(height: 3),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (dayLeaves.isNotEmpty)
                                Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.symmetric(horizontal: 1),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF16A34A),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ...List.generate(
                                dayEvents.length > 3 ? 3 : dayEvents.length,
                                (_) => Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.symmetric(horizontal: 1),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF2563EB),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                              if (dayEvents.length > 3)
                                Padding(
                                  padding: const EdgeInsets.only(left: 1),
                                  child: Text(
                                    '+',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      height: 1.0,
                                      color: isDark
                                          ? const Color(0xFF60A5FA)
                                          : const Color(0xFF2563EB),
                                    ),
                                  ),
                                ),
                              if (isSelected && provider.selectedDateReminders.isNotEmpty)
                                Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.symmetric(horizontal: 1),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFF59E0B),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              if (isSelected && provider.selectedDateNotes.isNotEmpty)
                                Container(
                                  width: 5,
                                  height: 5,
                                  margin: const EdgeInsets.symmetric(horizontal: 1),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF8B5CF6),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Day Number Header + Add (+) button
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              if (isToday)
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF2563EB),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '$dayNumber',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                )
                              else if (isSelected)
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '$dayNumber',
                                    style: TextStyle(
                                      color: isDark ? Colors.white : const Color(0xFF334155),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                )
                              else
                                Padding(
                                  padding: const EdgeInsets.only(left: 2),
                                  child: Text(
                                    '$dayNumber',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B),
                                    ),
                                  ),
                                ),
                              InkWell(
                                onTap: () {
                                  provider.selectDate(cellDate);
                                  _showCreateItemDialog(initialDate: cellDate);
                                },
                                borderRadius: BorderRadius.circular(10),
                                child: const Padding(
                                  padding: EdgeInsets.all(2.0),
                                  child: Icon(
                                    Icons.add_rounded,
                                    size: 16,
                                    color: Color(0xFF94A3B8),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),

                          // Leaves/Holidays (Green chips)
                          ...dayLeaves.take(1).map((h) => _buildLeaveChip(h)),

                          // Real Events (Blue chips)
                          ...dayEvents
                              .take(dayLeaves.isNotEmpty ? 1 : 2)
                              .map((e) => _buildEventChip(e)),

                          if (dayEvents.length > (dayLeaves.isNotEmpty ? 1 : 2))
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Text(
                                '+${dayEvents.length - (dayLeaves.isNotEmpty ? 1 : 2)} more',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? const Color(0xFF60A5FA)
                                      : const Color(0xFF2563EB),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            );
          }),
        );
      }),
    );
  }

  Widget _buildMobileAgendaCard(CalendarProvider provider, bool isDark) {
    final selectedDate = provider.selectedDate;
    final dayLeaves = HolidayHelper.getLeavesForMonth(
      selectedDate.year,
      selectedDate.month,
    ).where((h) => h.date.day == selectedDate.day).toList();

    final dayEvents = provider.events.where((e) {
      if (!e.matchesDate(selectedDate)) return false;
      return e.matchesApp(_selectedAppFilter);
    }).toList();

    final dayReminders = provider.selectedDateReminders;
    final dayNotes = provider.selectedDateNotes;

    final dateFormatted = _formatDateOverviewTitle(selectedDate);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textCol = isDark ? Colors.white : const Color(0xFF0F172A);
    final totalCount =
        dayLeaves.length + dayEvents.length + dayReminders.length + dayNotes.length;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'AGENDA',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                            letterSpacing: 0.5,
                          ),
                        ),
                        if (totalCount > 0) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1E3A8A).withValues(alpha: 0.45)
                                  : const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$totalCount item${totalCount == 1 ? '' : 's'}',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isDark
                                    ? const Color(0xFF93C5FD)
                                    : const Color(0xFF2563EB),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateFormatted,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: textCol,
                      ),
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: () => _showCreateItemDialog(initialDate: selectedDate),
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF2563EB),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_rounded, size: 16, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'Add',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (totalCount == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No events, notes, or reminders scheduled for this date.',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                ),
              ),
            )
          else ...[
            if (dayLeaves.isNotEmpty) ...[
              ...dayLeaves.map((h) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildLeaveChip(h),
                  )),
            ],
            if (dayEvents.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'EVENTS (${dayEvents.length})',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
              ...dayEvents.map((e) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildAgendaEventItem(
                      e,
                      isDark,
                      onTap: () => _showEditEventDialog(e),
                    ),
                  )),
            ],
            if (dayReminders.isNotEmpty) ...[
              if (dayEvents.isNotEmpty || dayLeaves.isNotEmpty)
                const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'REMINDERS (${dayReminders.length})',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
              ...dayReminders.map((r) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildAgendaReminderItem(r, provider, isDark),
                  )),
            ],
            if (dayNotes.isNotEmpty) ...[
              if (dayEvents.isNotEmpty ||
                  dayLeaves.isNotEmpty ||
                  dayReminders.isNotEmpty)
                const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  'NOTES (${dayNotes.length})',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ),
              ),
              ...dayNotes.map((n) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildAgendaNoteItem(n, provider, isDark),
                  )),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildAgendaEventItem(
    CalendarEvent e,
    bool isDark, {
    VoidCallback? onTap,
  }) {
    final startStr =
        '${e.startTime.hour.toString().padLeft(2, '0')}:${e.startTime.minute.toString().padLeft(2, '0')}';
    final endStr =
        '${e.endTime.hour.toString().padLeft(2, '0')}:${e.endTime.minute.toString().padLeft(2, '0')}';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF1E3A8A).withValues(alpha: 0.28)
              : const Color(0xFFF0F7FF),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? const Color(0xFF1D4ED8).withValues(alpha: 0.45)
                : const Color(0xFFDBEAFE),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 3,
              height: e.description.trim().isNotEmpty ? 36 : 22,
              margin: const EdgeInsets.only(top: 2, right: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 13,
                                  color: Color(0xFF2563EB),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '$startStr - $endStr',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFF1D4ED8),
                                  ),
                                ),
                              ],
                            ),
                            if (e.applicationName.trim().isNotEmpty)
                              _buildAppSourceBadge(
                                e.applicationName,
                                isDark: isDark,
                                textColor: isDark
                                    ? const Color(0xFF93C5FD)
                                    : const Color(0xFF1D4ED8),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A).withValues(alpha: 0.5)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          e.category,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    e.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  if (e.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      e.description.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatRepeatLabel(String? repeatType) {
    switch ((repeatType ?? 'none').trim().toLowerCase()) {
      case 'daily':
        return 'Daily';
      case 'weekly':
        return 'Weekly';
      case 'monthly':
        return 'Monthly';
      case 'yearly':
        return 'Yearly';
      default:
        return 'None';
    }
  }

  Widget _buildNotificationStatusBadge(
    CalendarReminder reminder, {
    required bool isDark,
  }) {
    final status = (reminder.notificationStatus ?? 'pending').trim().toLowerCase();
    final Color bg;
    final Color border;
    final Color fg;
    final IconData icon;
    final String label;

    switch (status) {
      case 'scheduled':
        bg = isDark
            ? const Color(0xFF064E3B).withValues(alpha: 0.45)
            : const Color(0xFFECFDF5);
        border = isDark
            ? const Color(0xFF10B981).withValues(alpha: 0.5)
            : const Color(0xFFA7F3D0);
        fg = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF047857);
        icon = Icons.mark_email_read_outlined;
        label = 'Email scheduled';
        break;
      case 'sent':
      case 'delivered':
        bg = isDark
            ? const Color(0xFF1E3A8A).withValues(alpha: 0.45)
            : const Color(0xFFEFF6FF);
        border = isDark
            ? const Color(0xFF3B82F6).withValues(alpha: 0.5)
            : const Color(0xFFBFDBFE);
        fg = isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
        icon = Icons.mark_email_read_rounded;
        label = 'Email sent';
        break;
      case 'failed':
        bg = isDark
            ? const Color(0xFF7F1D1D).withValues(alpha: 0.45)
            : const Color(0xFFFEF2F2);
        border = isDark
            ? const Color(0xFFEF4444).withValues(alpha: 0.5)
            : const Color(0xFFFECACA);
        fg = isDark ? const Color(0xFFFCA5A5) : const Color(0xFFB91C1C);
        icon = Icons.mail_lock_outlined;
        label = 'Email failed';
        break;
      default:
        bg = isDark
            ? const Color(0xFF78350F).withValues(alpha: 0.35)
            : const Color(0xFFFEF3C7);
        border = isDark
            ? const Color(0xFFD97706).withValues(alpha: 0.45)
            : const Color(0xFFFDE68A);
        fg = isDark ? const Color(0xFFFCD34D) : const Color(0xFFB45309);
        icon = Icons.mail_outline_rounded;
        label = 'Email pending';
        break;
    }

    final email = reminder.notificationEmail?.trim() ?? '';

    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: border, width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 11, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
        if (email.isNotEmpty)
          Text(
            email,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: isDark
                  ? const Color(0xFF94A3B8)
                  : const Color(0xFF64748B),
            ),
          ),
      ],
    );
  }

  void _showEditReminderDialog(CalendarReminder reminder) {
    final provider = context.read<CalendarProvider>();
    final titleController = TextEditingController(text: reminder.title);
    final descController = TextEditingController(text: reminder.description);

    DateTime reminderDate =
        DateTime.tryParse(reminder.date)?.toLocal() ?? provider.selectedDate;
    final timeParts = reminder.time.trim().split(':');
    TimeOfDay reminderTime = TimeOfDay(
      hour: timeParts.isNotEmpty ? (int.tryParse(timeParts[0]) ?? 9) : 9,
      minute: timeParts.length > 1 ? (int.tryParse(timeParts[1]) ?? 0) : 0,
    );
    String repeatType = (reminder.repeatType ?? 'none').trim().toLowerCase();
    if (!const ['none', 'daily', 'weekly', 'monthly', 'yearly']
        .contains(repeatType)) {
      repeatType = 'none';
    }
    bool notifyByEmail = reminder.isEmailNotification ||
        (reminder.notificationEmail?.trim().isNotEmpty ?? false);
    final notificationEmailController = TextEditingController(
      text: reminder.notificationEmail?.trim().isNotEmpty == true
          ? reminder.notificationEmail!.trim()
          : (provider.authProvider?.user?.email ?? ''),
    );
    String? selectedCategoryId = reminder.categoryId;
    bool isAddingCategory = false;
    final newCatNameController = TextEditingController();
    String? emailValidationError;

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final isDark = Theme.of(context).brightness == Brightness.dark;
            final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
            final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
            final labelColor =
                isDark ? const Color(0xFFE2E8F0) : const Color(0xFF1E293B);
            final fieldFill =
                isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
            final borderColor =
                isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);

            return Dialog(
              backgroundColor: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: isDark ? BorderSide(color: borderColor) : BorderSide.none,
              ),
              insetPadding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Edit Reminder',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold,
                                  color: textColor,
                                ),
                              ),
                            ),
                            InkWell(
                              onTap: () => Navigator.pop(dialogCtx),
                              borderRadius: BorderRadius.circular(20),
                              child: const Padding(
                                padding: EdgeInsets.all(4.0),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 20,
                                  color: Color(0xFF94A3B8),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (reminder.isEmailNotification ||
                            (reminder.notificationStatus?.trim().isNotEmpty ??
                                false)) ...[
                          const SizedBox(height: 10),
                          _buildNotificationStatusBadge(
                            reminder,
                            isDark: isDark,
                          ),
                        ],
                        const SizedBox(height: 16),
                        Text(
                          'Title',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: labelColor,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: titleController,
                          style: TextStyle(color: textColor, fontSize: 13),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: fieldFill,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: Color(0xFF2563EB)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Date',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: labelColor,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: () async {
                                      final picked = await showDatePicker(
                                        context: context,
                                        initialDate: reminderDate,
                                        firstDate: DateTime(2020),
                                        lastDate: DateTime(2035),
                                      );
                                      if (picked != null) {
                                        setDialogState(
                                            () => reminderDate = picked);
                                      }
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: fieldFill,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: borderColor),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              CalendarProvider.formatDate(
                                                  reminderDate),
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: textColor,
                                              ),
                                            ),
                                          ),
                                          const Icon(
                                            Icons.calendar_today_rounded,
                                            size: 16,
                                            color: Color(0xFF64748B),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Reminder Time',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: labelColor,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: () async {
                                      final picked = await showTimePicker(
                                        context: context,
                                        initialTime: reminderTime,
                                      );
                                      if (picked != null) {
                                        setDialogState(
                                            () => reminderTime = picked);
                                      }
                                    },
                                    borderRadius: BorderRadius.circular(12),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 12,
                                      ),
                                      decoration: BoxDecoration(
                                        color: fieldFill,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: borderColor),
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              _formatTime12h(reminderTime),
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: textColor,
                                              ),
                                            ),
                                          ),
                                          const Icon(
                                            Icons.access_time_rounded,
                                            size: 16,
                                            color: Color(0xFF64748B),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Repeat',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: labelColor,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                            color: fieldFill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: borderColor),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: repeatType,
                              isExpanded: true,
                              dropdownColor: cardBg,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: textColor,
                              ),
                              items: const [
                                DropdownMenuItem(
                                    value: 'none', child: Text('None')),
                                DropdownMenuItem(
                                    value: 'daily', child: Text('Daily')),
                                DropdownMenuItem(
                                    value: 'weekly', child: Text('Weekly')),
                                DropdownMenuItem(
                                    value: 'monthly', child: Text('Monthly')),
                                DropdownMenuItem(
                                    value: 'yearly', child: Text('Yearly')),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setDialogState(() => repeatType = val);
                                }
                              },
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _buildCategorySelector(
                          provider: provider,
                          selectedCategoryId: selectedCategoryId,
                          isAddingCategory: isAddingCategory,
                          newCatNameController: newCatNameController,
                          onAddingCategoryChanged: (adding) {
                            setDialogState(() => isAddingCategory = adding);
                          },
                          onCategorySelected: (catId) {
                            setDialogState(() => selectedCategoryId = catId);
                          },
                        ),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: fieldFill,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: borderColor),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  const Icon(
                                    Icons.mail_outline_rounded,
                                    size: 18,
                                    color: Color(0xFF2563EB),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Email Notification',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: textColor,
                                      ),
                                    ),
                                  ),
                                  Switch.adaptive(
                                    value: notifyByEmail,
                                    activeTrackColor: const Color(0xFF2563EB),
                                    onChanged: (val) {
                                      setDialogState(() {
                                        notifyByEmail = val;
                                        emailValidationError = null;
                                      });
                                    },
                                  ),
                                ],
                              ),
                              if (notifyByEmail) ...[
                                const SizedBox(height: 8),
                                TextField(
                                  controller: notificationEmailController,
                                  keyboardType: TextInputType.emailAddress,
                                  style:
                                      TextStyle(fontSize: 13, color: textColor),
                                  onChanged: (_) {
                                    if (emailValidationError != null) {
                                      setDialogState(
                                          () => emailValidationError = null);
                                    }
                                  },
                                  decoration: InputDecoration(
                                    labelText: 'Notification Email',
                                    errorText: emailValidationError,
                                    filled: true,
                                    fillColor: cardBg,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide:
                                          BorderSide(color: borderColor),
                                    ),
                                    enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide:
                                          BorderSide(color: borderColor),
                                    ),
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                      borderSide: const BorderSide(
                                        color: Color(0xFF2563EB),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Description',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: labelColor,
                          ),
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: descController,
                          maxLines: 3,
                          minLines: 2,
                          style: TextStyle(fontSize: 13, color: textColor),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: fieldFill,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: borderColor),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  const BorderSide(color: Color(0xFF2563EB)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              TextButton.icon(
                                onPressed: () async {
                                  try {
                                    await provider.deleteReminder(reminder.id);
                                    if (dialogCtx.mounted) {
                                      Navigator.pop(dialogCtx);
                                    }
                                  } catch (e) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(content: Text('Failed: $e')),
                                      );
                                    }
                                  }
                                },
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: Color(0xFFEF4444),
                                ),
                                label: const Text(
                                  'Delete',
                                  style: TextStyle(
                                    color: Color(0xFFEF4444),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(dialogCtx),
                                    child: const Text(
                                      'Cancel',
                                      style: TextStyle(
                                        color: Color(0xFF475569),
                                        fontWeight: FontWeight.w500,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  ElevatedButton(
                                    onPressed: () async {
                                      if (titleController.text.trim().isEmpty) {
                                        return;
                                      }
                                      final notifyEmail =
                                          notificationEmailController.text
                                              .trim();
                                      if (notifyByEmail &&
                                          (notifyEmail.isEmpty ||
                                              !notifyEmail.contains('@'))) {
                                        setDialogState(() {
                                          emailValidationError =
                                              'Enter a valid email address';
                                        });
                                        return;
                                      }
                                      try {
                                        String? catId = selectedCategoryId;
                                        if (isAddingCategory &&
                                            newCatNameController.text
                                                .trim()
                                                .isNotEmpty) {
                                          final createdCat =
                                              await provider.createCategory(
                                            name: newCatNameController.text
                                                .trim(),
                                            color: '#2563EB',
                                          );
                                          catId = createdCat.id;
                                        }
                                        final timeStr =
                                            '${reminderTime.hour.toString().padLeft(2, '0')}:${reminderTime.minute.toString().padLeft(2, '0')}';
                                        final scheduledUtcIso = DateTime(
                                          reminderDate.year,
                                          reminderDate.month,
                                          reminderDate.day,
                                          reminderTime.hour,
                                          reminderTime.minute,
                                        ).toUtc().toIso8601String();

                                        await provider.updateReminder(
                                          reminder.id,
                                          title: titleController.text.trim(),
                                          date: scheduledUtcIso,
                                          time: timeStr,
                                          description:
                                              descController.text.trim(),
                                          repeatType: repeatType,
                                          categoryId: (catId != null &&
                                                  catId.trim().isNotEmpty)
                                              ? catId.trim()
                                              : null,
                                          notificationType:
                                              notifyByEmail ? 'email' : 'none',
                                          notificationEmail: notifyByEmail
                                              ? notifyEmail
                                              : null,
                                        );
                                        if (dialogCtx.mounted) {
                                          Navigator.pop(dialogCtx);
                                        }
                                      } catch (e) {
                                        if (mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            SnackBar(
                                                content: Text('Failed: $e')),
                                          );
                                        }
                                      }
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF2563EB),
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 18,
                                        vertical: 12,
                                      ),
                                    ),
                                    child: const Text(
                                      'Save reminder',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildAgendaReminderItem(
    CalendarReminder reminder,
    CalendarProvider provider,
    bool isDark,
  ) {
    final isDone = reminder.isCompleted;
    final showEmailInfo = reminder.isEmailNotification ||
        (reminder.notificationEmail?.trim().isNotEmpty ?? false) ||
        (reminder.notificationStatus?.trim().isNotEmpty ?? false);
    final categoryName = reminder.categoryName;

    return InkWell(
      onTap: () => _showEditReminderDialog(reminder),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF78350F).withValues(alpha: 0.22)
              : const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDark
                ? const Color(0xFFD97706).withValues(alpha: 0.4)
                : const Color(0xFFFDE68A),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            InkWell(
              onTap: isDone
                  ? null
                  : () async {
                      try {
                        await provider.completeReminder(reminder.id);
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Failed: $e')),
                          );
                        }
                      }
                    },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.only(top: 1, right: 8),
                child: Icon(
                  isDone
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: isDone
                      ? const Color(0xFF16A34A)
                      : const Color(0xFFD97706),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (reminder.time.trim().isNotEmpty ||
                      reminder.applicationName.trim().isNotEmpty ||
                      reminder.hasRepeat ||
                      categoryName != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (reminder.time.trim().isNotEmpty)
                            Text(
                              reminder.time.trim(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? const Color(0xFFFCD34D)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          if (reminder.applicationName.trim().isNotEmpty)
                            _buildAppSourceBadge(
                              reminder.applicationName,
                              isDark: isDark,
                              textColor: isDark
                                  ? const Color(0xFFFCD34D)
                                  : const Color(0xFFB45309),
                            ),
                          if (reminder.hasRepeat)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0F172A)
                                        .withValues(alpha: 0.5)
                                    : Colors.white.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFFD97706)
                                          .withValues(alpha: 0.35)
                                      : const Color(0xFFFCD34D),
                                  width: 0.7,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.repeat_rounded,
                                    size: 10,
                                    color: isDark
                                        ? const Color(0xFFFCD34D)
                                        : const Color(0xFFB45309),
                                  ),
                                  const SizedBox(width: 2.5),
                                  Text(
                                    _formatRepeatLabel(reminder.repeatType),
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? const Color(0xFFFCD34D)
                                          : const Color(0xFFB45309),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (categoryName != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0F172A)
                                        .withValues(alpha: 0.5)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                categoryName,
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF475569),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Text(
                    reminder.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                  ),
                  if (reminder.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      reminder.description.trim(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ],
                  if (showEmailInfo) ...[
                    const SizedBox(height: 6),
                    _buildNotificationStatusBadge(reminder, isDark: isDark),
                  ],
                ],
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 17,
                color:
                    isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
              onPressed: () async {
                try {
                  await provider.deleteReminder(reminder.id);
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed: $e')),
                    );
                  }
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAgendaNoteItem(
    CalendarDateNote note,
    CalendarProvider provider,
    bool isDark,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF4C1D95).withValues(alpha: 0.25)
            : const Color(0xFFF5F3FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? const Color(0xFF7C3AED).withValues(alpha: 0.4)
              : const Color(0xFFDDD6FE),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2, right: 8),
            child: Icon(
              Icons.sticky_note_2_rounded,
              size: 17,
              color: Color(0xFF7C3AED),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (note.applicationName.trim().isNotEmpty) ...[
                  _buildAppSourceBadge(
                    note.applicationName,
                    isDark: isDark,
                    textColor: isDark
                        ? const Color(0xFFC4B5FD)
                        : const Color(0xFF6D28D9),
                  ),
                  const SizedBox(height: 3),
                ],
                Text(
                  note.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                if (note.content.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    note.content.trim(),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark
                          ? const Color(0xFFCBD5E1)
                          : const Color(0xFF475569),
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            icon: Icon(
              Icons.delete_outline_rounded,
              size: 17,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
            onPressed: () async {
              try {
                await provider.deleteDateNote(note.id);
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed: $e')),
                  );
                }
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildLeaveChip(CalendarHoliday holiday) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFFD1FAE5), width: 0.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🌍 ', style: TextStyle(fontSize: 10)),
          Expanded(
            child: Text(
              holiday.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF16A34A),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAppSourceBadge(
    String applicationName, {
    required bool isDark,
    bool compact = false,
    Color? textColor,
  }) {
    final rawName = applicationName.trim();
    if (rawName.isEmpty) return const SizedBox.shrink();

    final lower = rawName.toLowerCase();
    String? assetPath;
    String displayLabel = rawName;
    if (lower.contains('bnx')) {
      assetPath = 'assets/bnx_mail_logo.png';
      if (compact) displayLabel = 'BNX';
    } else if (lower.contains('cliks business')) {
      assetPath = 'assets/cliks_business_img.png';
      if (compact) displayLabel = 'Cliks Biz';
    } else if (lower.contains('cliks')) {
      assetPath = 'assets/cliks_logo.png';
    } else if (lower.contains('bit tool') ||
        lower.contains('bit-tool') ||
        lower.contains('bit_tool')) {
      assetPath = 'assets/bit_tool_logo.png';
      if (compact) displayLabel = 'Bit';
    }

    final resolvedColor = textColor ??
        (isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155));

    final iconWidget = assetPath != null
        ? Image.asset(
            assetPath,
            width: compact ? 10 : 12,
            height: compact ? 10 : 12,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => Icon(
              Icons.apps_rounded,
              size: compact ? 10 : 11,
              color: resolvedColor,
            ),
          )
        : Icon(
            Icons.apps_rounded,
            size: compact ? 10 : 11,
            color: resolvedColor,
          );

    if (compact) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          iconWidget,
          const SizedBox(width: 2),
          Text(
            displayLabel,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: resolvedColor,
            ),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.black.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          iconWidget,
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              displayLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: resolvedColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEventChip(CalendarEvent e) {
    final startTimeStr =
        '${e.startTime.hour.toString().padLeft(2, '0')}:${e.startTime.minute.toString().padLeft(2, '0')}';

    return InkWell(
      onTap: () => _showEditEventDialog(e),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 2),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFDBEAFE), width: 0.5),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today_rounded,
              size: 10,
              color: Color(0xFF2563EB),
            ),
            const SizedBox(width: 3),
            if (e.applicationName.trim().isNotEmpty) ...[
              _buildAppSourceBadge(
                e.applicationName,
                isDark: false,
                compact: true,
                textColor: const Color(0xFF2563EB),
              ),
              const SizedBox(width: 3),
            ],
            Expanded(
              child: Text(
                '$startTimeStr ${e.title}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF2563EB),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // Search Results Overlay / Card
  // ==========================================

  Widget _buildSearchResultsCard(CalendarProvider provider) {
    final res = provider.searchResults!;
    final total = res.events.length + res.reminders.length + res.notes.length;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Search Results for "${provider.searchQuery}" ($total found)',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Color(0xFF1E40AF),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close, size: 16),
                onPressed: () {
                  _searchController.clear();
                  provider.clearSearch();
                },
              ),
            ],
          ),
          if (res.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No matching calendar records found.',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 13),
              ),
            )
          else ...[
            if (res.events.isNotEmpty) ...[
              const Text('Events:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              ...res.events.map((e) => Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      dense: true,
                      title: Text(e.title),
                      subtitle: Text(
                          '${e.startTime.day}/${e.startTime.month}/${e.startTime.year} - ${e.categoryName}'),
                      onTap: () => _showEditEventDialog(e),
                    ),
                  )),
            ],
            if (res.reminders.isNotEmpty) ...[
              const Text('Reminders:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              ...res.reminders.map((r) => Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      dense: true,
                      title: Text(r.title),
                      subtitle: Text('${r.date} ${r.time}'),
                    ),
                  )),
            ],
            if (res.notes.isNotEmpty) ...[
              const Text('Date Notes:',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              ...res.notes.map((n) => Material(
                    type: MaterialType.transparency,
                    child: ListTile(
                      dense: true,
                      title: Text(n.title),
                      subtitle: Text(n.content),
                    ),
                  )),
            ],
          ],
        ],
      ),
    );
  }
}
