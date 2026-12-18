import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/note_model.dart';
import '../../core/providers/notes_provider.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  String _selectedFilter = 'All Apps';
  bool _isSavingInline = false;

  // Inline note creation controllers
  final TextEditingController _inlineTitleController = TextEditingController();
  final TextEditingController _inlineContentController = TextEditingController();
  bool _inlineIsPinned = false;
  String _inlineCategory = 'Bit tool';
  String _inlineColorHex = '#FFFFFF';
  bool _showInlinePalette = false;
  bool _isChecklistMode = false;
  final List<({TextEditingController controller, bool checked})> _checklistItems = [];
  Uint8List? _attachedImageBytes;
  String? _attachedImageName;

  final List<String> _filterTabs = [
    'All Apps',
    'Archived',
    'Cliks',
    'BNX Mail',
    'Cliks Business',
    'Bit tool',
  ];

  final List<Map<String, dynamic>> _pastelColors = [
    {'name': 'White', 'hex': '#FFFFFF', 'color': const Color(0xFFFFFFFF)},
    {'name': 'Coral', 'hex': '#FECACA', 'color': const Color(0xFFFECACA)},
    {'name': 'Peach', 'hex': '#FED7AA', 'color': const Color(0xFFFED7AA)},
    {'name': 'Yellow', 'hex': '#FDE68A', 'color': const Color(0xFFFDE68A)},
    {'name': 'Mint', 'hex': '#BBF7D0', 'color': const Color(0xFFBBF7D0)},
    {'name': 'Teal', 'hex': '#A7F3D0', 'color': const Color(0xFFA7F3D0)},
    {'name': 'Ice Blue', 'hex': '#BFDBFE', 'color': const Color(0xFFBFDBFE)},
    {'name': 'Lavender', 'hex': '#DDD6FE', 'color': const Color(0xFFDDD6FE)},
    {'name': 'Pink', 'hex': '#FBCFE8', 'color': const Color(0xFFFBCFE8)},
    {'name': 'Slate', 'hex': '#E2E8F0', 'color': const Color(0xFFE2E8F0)},
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<NotesProvider>();
      if (provider.status == NotesStatus.initial) {
        provider.fetchNotes(allApps: true);
      }
    });
  }

  @override
  void dispose() {
    _inlineTitleController.dispose();
    _inlineContentController.dispose();
    for (final item in _checklistItems) {
      item.controller.dispose();
    }
    super.dispose();
  }

  Color _parseColor(String colorStr) {
    try {
      final trimmed = colorStr.trim();
      // Handle rgba(r, g, b, a)
      if (trimmed.startsWith('rgba(') && trimmed.endsWith(')')) {
        final parts = trimmed
            .substring(5, trimmed.length - 1)
            .split(',')
            .map((s) => s.trim())
            .toList();
        if (parts.length == 4) {
          final r = int.parse(parts[0]);
          final g = int.parse(parts[1]);
          final b = int.parse(parts[2]);
          final a = double.parse(parts[3]);
          return Color.fromRGBO(r, g, b, a);
        }
      }
      // Handle rgb(r, g, b)
      if (trimmed.startsWith('rgb(') && trimmed.endsWith(')')) {
        final parts = trimmed
            .substring(4, trimmed.length - 1)
            .split(',')
            .map((s) => s.trim())
            .toList();
        if (parts.length == 3) {
          final r = int.parse(parts[0]);
          final g = int.parse(parts[1]);
          final b = int.parse(parts[2]);
          return Color.fromRGBO(r, g, b, 1.0);
        }
      }
      // Handle Hex
      final clean = trimmed.replaceAll('#', '');
      if (clean.length == 6) {
        return Color(int.parse('FF$clean', radix: 16));
      } else if (clean.length == 8) {
        return Color(int.parse(clean, radix: 16));
      }
    } catch (_) {}
    return const Color(0xFFA7F3D0);
  }

  Future<void> _saveInlineNote() async {
    final title = _inlineTitleController.text.trim();
    final buffer = StringBuffer();
    if (_isChecklistMode && _checklistItems.isNotEmpty) {
      for (final item in _checklistItems) {
        final text = item.controller.text.trim();
        if (text.isNotEmpty) {
          buffer.writeln('${item.checked ? '[x]' : '[ ]'} $text');
        }
      }
    } else {
      buffer.write(_inlineContentController.text.trim());
    }
    if (_attachedImageName != null && _attachedImageName!.isNotEmpty) {
      if (buffer.isNotEmpty) buffer.writeln();
      buffer.write('[Image: $_attachedImageName]');
    }
    final content = buffer.toString().trim();
    if (title.isEmpty && content.isEmpty) return;

    setState(() => _isSavingInline = true);
    final provider = context.read<NotesProvider>();

    try {
      await provider.createNote(
        title: title.isEmpty ? 'Untitled' : title,
        content: content,
        color: _inlineColorHex == '#FFFFFF' ? '#A7F3D0' : _inlineColorHex,
        isPinned: _inlineIsPinned,
        applicationName: _inlineCategory,
      );

      _clearInlineNote();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Note created successfully'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to create note: $e'),
            backgroundColor: Colors.redAccent,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingInline = false);
      }
    }
  }

  void _clearInlineNote() {
    _inlineTitleController.clear();
    _inlineContentController.clear();
    for (final item in _checklistItems) {
      item.controller.dispose();
    }
    setState(() {
      _inlineIsPinned = false;
      _inlineColorHex = '#FFFFFF';
      _inlineCategory = 'Bit tool';
      _showInlinePalette = false;
      _isChecklistMode = false;
      _checklistItems.clear();
      _attachedImageBytes = null;
      _attachedImageName = null;
    });
  }

  void _toggleChecklistMode() {
    setState(() {
      _isChecklistMode = !_isChecklistMode;
      if (_isChecklistMode) {
        if (_checklistItems.isEmpty) {
          final lines = _inlineContentController.text
              .split('\n')
              .map((l) => l.trim())
              .where((l) => l.isNotEmpty)
              .toList();
          if (lines.isEmpty) {
            _checklistItems.add((
              controller: TextEditingController(),
              checked: false,
            ));
          } else {
            for (final line in lines) {
              final isChecked = line.startsWith('[x] ');
              final clean = line
                  .replaceFirst('[x] ', '')
                  .replaceFirst('[ ] ', '');
              _checklistItems.add((
                controller: TextEditingController(text: clean),
                checked: isChecked,
              ));
            }
          }
        }
      } else {
        final text = _checklistItems
            .map((i) => i.controller.text.trim())
            .where((t) => t.isNotEmpty)
            .join('\n');
        _inlineContentController.text = text;
        for (final item in _checklistItems) {
          item.controller.dispose();
        }
        _checklistItems.clear();
      }
    });
  }

  Future<void> _pickInlineImage() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (result != null && result.files.isNotEmpty && mounted) {
        final file = result.files.first;
        setState(() {
          _attachedImageBytes = file.bytes;
          _attachedImageName = file.name;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pick image: $e')),
        );
      }
    }
  }

  void _showNoteEditDialog(NoteModel note) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final titleController = TextEditingController(text: note.title);
    final contentController = TextEditingController(text: note.content);
    String category = note.applicationName;
    String colorHex = note.color;
    bool isPinned = note.isPinned;
    bool isSaving = false;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
            final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
            final borderColor = isDark
                ? const Color(0xFF334155)
                : const Color(0xFFE2E8F0);

            return Dialog(
              backgroundColor: cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: isDark ? BorderSide(color: borderColor) : BorderSide.none,
              ),
              insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 460),
                padding: const EdgeInsets.all(24),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Edit Note',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: textColor,
                            ),
                          ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: titleController,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Note Title...',
                        hintStyle: TextStyle(
                          color: isDark
                              ? const Color(0xFF64748B)
                              : const Color(0xFF94A3B8),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: borderColor),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: contentController,
                      maxLines: 4,
                      style: TextStyle(color: textColor, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: "What's on your mind?",
                        hintStyle: TextStyle(
                          color: isDark
                              ? const Color(0xFF64748B)
                              : const Color(0xFF94A3B8),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: borderColor),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: isSaving ? null : () => Navigator.pop(ctx),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: isSaving
                              ? null
                              : () async {
                                  setDialogState(() => isSaving = true);
                                  try {
                                    await context.read<NotesProvider>().updateNote(
                                          note.id,
                                          title: titleController.text.trim(),
                                          content: contentController.text.trim(),
                                          category: category,
                                          colorHex: colorHex,
                                          isPinned: isPinned,
                                        );
                                    if (ctx.mounted) {
                                      Navigator.pop(ctx);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Note updated successfully'),
                                          duration: Duration(seconds: 2),
                                        ),
                                      );
                                    }
                                  } catch (e) {
                                    setDialogState(() => isSaving = false);
                                    if (ctx.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Failed to update note: $e'),
                                          backgroundColor: Colors.redAccent,
                                        ),
                                      );
                                    }
                                  }
                                },
                          child: isSaving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    valueColor:
                                        AlwaysStoppedAnimation<Color>(Colors.white),
                                  ),
                                )
                              : const Text('Save'),
                        ),
                      ],
                    ),
                  ],
                ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showDeleteConfirmDialog(NoteModel note) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            'Delete Note',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          content: Text(
            'Are you sure you want to delete "${note.displayTitle}"? This action cannot be undone.',
            style: TextStyle(
              color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              onPressed: () async {
                Navigator.pop(ctx);
                try {
                  await context.read<NotesProvider>().deleteNote(note.id);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Note deleted successfully'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Failed to delete note: $e'),
                        backgroundColor: Colors.redAccent,
                      ),
                    );
                  }
                }
              },
              child: const Text('Delete'),
            ),
          ],
        );
      },
    );
  }

  void _showColorPickerSheet(NoteModel note) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Change Note Color',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: _pastelColors.map((c) {
                  return GestureDetector(
                    onTap: () async {
                      Navigator.pop(ctx);
                      try {
                        await context.read<NotesProvider>().updateNote(
                              note.id,
                              colorHex: c['hex'] as String,
                            );
                      } catch (e) {
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Failed to update color: $e'),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                        }
                      }
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: c['color'] as Color,
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final notesProvider = Provider.of<NotesProvider>(context);

    // Filter notes based on selected tab
    final filteredNotes = notesProvider.notes.where((n) {
      if (_selectedFilter == 'Archived') {
        return n.isArchived;
      }
      // Non-archived tabs should not show archived notes
      if (n.isArchived) return false;

      if (_selectedFilter == 'All Apps') return true;
      return n.applicationName.toLowerCase() == _selectedFilter.toLowerCase();
    }).toList();

    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 768;

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(
        horizontal: isDesktop ? 20 : 12,
        vertical: 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ─── Inline Note Creation Box ────────────────────────────────────
          Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 560),
              width: double.infinity,
              decoration: BoxDecoration(
                color: _inlineColorHex == '#FFFFFF'
                    ? (isDark ? const Color(0xFF1E293B) : Colors.white)
                    : (isDark
                          ? _parseColor(_inlineColorHex).withValues(alpha: 0.25)
                          : _parseColor(_inlineColorHex)),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFE2E8F0),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              padding: EdgeInsets.symmetric(
                horizontal: isDesktop ? 20 : 12,
                vertical: 16,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Title Row with Pin Icon
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _inlineTitleController,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                          decoration: InputDecoration(
                            hintText: 'Note Title',
                            hintStyle: TextStyle(
                              color: isDark
                                  ? const Color(0xFF64748B)
                                  : const Color(0xFF94A3B8),
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          setState(() {
                            _inlineIsPinned = !_inlineIsPinned;
                          });
                        },
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(
                            _inlineIsPinned
                                ? Icons.push_pin
                                : Icons.push_pin_outlined,
                            size: 20,
                            color: _inlineIsPinned
                                ? const Color(0xFF2563EB)
                                : (isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF64748B)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Content Field or Checklist Mode
                  if (_isChecklistMode)
                    Column(
                      children: [
                        ...List.generate(_checklistItems.length, (idx) {
                          final item = _checklistItems[idx];
                          return Row(
                            children: [
                              Checkbox(
                                value: item.checked,
                                visualDensity: VisualDensity.compact,
                                onChanged: (val) {
                                  setState(() {
                                    _checklistItems[idx] = (
                                      controller: item.controller,
                                      checked: val ?? false,
                                    );
                                  });
                                },
                              ),
                              Expanded(
                                child: TextField(
                                  controller: item.controller,
                                  style: TextStyle(
                                    fontSize: 14,
                                    decoration: item.checked
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: isDark
                                        ? const Color(0xFFE2E8F0)
                                        : const Color(0xFF334155),
                                  ),
                                  decoration: const InputDecoration(
                                    hintText: 'List item...',
                                    border: InputBorder.none,
                                    isDense: true,
                                  ),
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16),
                                visualDensity: VisualDensity.compact,
                                onPressed: () {
                                  setState(() {
                                    item.controller.dispose();
                                    _checklistItems.removeAt(idx);
                                    if (_checklistItems.isEmpty) {
                                      _isChecklistMode = false;
                                    }
                                  });
                                },
                              ),
                            ],
                          );
                        }),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () {
                              setState(() {
                                _checklistItems.add((
                                  controller: TextEditingController(),
                                  checked: false,
                                ));
                              });
                            },
                            icon: const Icon(Icons.add_rounded, size: 16),
                            label: const Text('Add item'),
                          ),
                        ),
                      ],
                    )
                  else
                    TextField(
                      controller: _inlineContentController,
                      maxLines: null,
                      minLines: 2,
                      style: TextStyle(
                        fontSize: 14,
                        color: isDark
                            ? const Color(0xFFE2E8F0)
                            : const Color(0xFF334155),
                      ),
                      decoration: InputDecoration(
                        hintText: "What's on your mind?",
                        hintStyle: TextStyle(
                          color: isDark
                              ? const Color(0xFF64748B)
                              : const Color(0xFF94A3B8),
                          fontSize: 14,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  if (_attachedImageName != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          if (_attachedImageBytes != null)
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.memory(
                                _attachedImageBytes!,
                                width: 48,
                                height: 48,
                                fit: BoxFit.cover,
                              ),
                            )
                          else
                            const Icon(Icons.image_outlined, size: 28),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _attachedImageName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: isDark
                                    ? Colors.white70
                                    : const Color(0xFF334155),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 16),
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              setState(() {
                                _attachedImageBytes = null;
                                _attachedImageName = null;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // Bottom Action Bar: Palette + Checklist + Image + Cancel + Save Note
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isNarrow = constraints.maxWidth < 420;
                      final isVeryNarrow = constraints.maxWidth < 320;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              InkWell(
                                onTap: () {
                                  setState(() {
                                    _showInlinePalette = !_showInlinePalette;
                                  });
                                },
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: EdgeInsets.all(isVeryNarrow ? 4 : 6),
                                  decoration: BoxDecoration(
                                    color: _showInlinePalette
                                        ? Colors.black.withValues(alpha: 0.08)
                                        : Colors.transparent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.palette_outlined,
                                    size: 19,
                                    color: isDark
                                        ? const Color(0xFFCBD5E1)
                                        : const Color(0xFF475569),
                                  ),
                                ),
                              ),
                              SizedBox(width: isVeryNarrow ? 2 : 4),
                              InkWell(
                                onTap: _toggleChecklistMode,
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: EdgeInsets.all(isVeryNarrow ? 4 : 6),
                                  decoration: BoxDecoration(
                                    color: _isChecklistMode
                                        ? const Color(0xFF2563EB)
                                              .withValues(alpha: 0.14)
                                        : Colors.transparent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.check_box_outlined,
                                    size: 19,
                                    color: _isChecklistMode
                                        ? const Color(0xFF2563EB)
                                        : (isDark
                                              ? const Color(0xFFCBD5E1)
                                              : const Color(0xFF475569)),
                                  ),
                                ),
                              ),
                              SizedBox(width: isVeryNarrow ? 2 : 4),
                              InkWell(
                                onTap: _pickInlineImage,
                                borderRadius: BorderRadius.circular(20),
                                child: Container(
                                  padding: EdgeInsets.all(isVeryNarrow ? 4 : 6),
                                  decoration: BoxDecoration(
                                    color: _attachedImageName != null
                                        ? const Color(0xFF2563EB)
                                              .withValues(alpha: 0.14)
                                        : Colors.transparent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.image_outlined,
                                    size: 19,
                                    color: _attachedImageName != null
                                        ? const Color(0xFF2563EB)
                                        : (isDark
                                              ? const Color(0xFFCBD5E1)
                                              : const Color(0xFF475569)),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        TextButton(
                                          onPressed: _isSavingInline
                                              ? null
                                              : _clearInlineNote,
                                          style: TextButton.styleFrom(
                                            minimumSize: isVeryNarrow
                                                ? Size.zero
                                                : null,
                                            tapTargetSize: isVeryNarrow
                                                ? MaterialTapTargetSize
                                                      .shrinkWrap
                                                : null,
                                            padding: EdgeInsets.symmetric(
                                              horizontal: isVeryNarrow
                                                  ? 6
                                                  : (isNarrow ? 8 : 14),
                                              vertical: 8,
                                            ),
                                            visualDensity: isNarrow
                                                ? VisualDensity.compact
                                                : null,
                                          ),
                                          child: Text(
                                            'Cancel',
                                            style: TextStyle(
                                              fontSize: isNarrow ? 12 : 13,
                                              fontWeight: FontWeight.w600,
                                              color: isDark
                                                  ? const Color(0xFF94A3B8)
                                                  : const Color(0xFF64748B),
                                            ),
                                          ),
                                        ),
                                        SizedBox(width: isNarrow ? 4 : 8),
                                        ElevatedButton(
                                          onPressed: _isSavingInline
                                              ? null
                                              : _saveInlineNote,
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                const Color(0xFF0F172A),
                                            foregroundColor: Colors.white,
                                            padding: EdgeInsets.symmetric(
                                              horizontal: isVeryNarrow
                                                  ? 8
                                                  : (isNarrow ? 12 : 18),
                                              vertical: isNarrow ? 8 : 10,
                                            ),
                                            visualDensity: isNarrow
                                                ? VisualDensity.compact
                                                : null,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            elevation: 0,
                                          ),
                                          child: _isSavingInline
                                              ? const SizedBox(
                                                  width: 14,
                                                  height: 14,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        valueColor:
                                                            AlwaysStoppedAnimation<
                                                              Color
                                                            >(Colors.white),
                                                      ),
                                                )
                                              : Text(
                                                  'Save Note',
                                                  style: TextStyle(
                                                    fontSize: isNarrow ? 12 : 13,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_showInlinePalette) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0F172A)
                                    : Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF334155)
                                      : const Color(0xFFE2E8F0),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.08),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: _pastelColors.map((c) {
                                  final hex = c['hex'] as String;
                                  final col = c['color'] as Color;
                                  final isSelected = _inlineColorHex == hex;
                                  return GestureDetector(
                                    onTap: () {
                                      setState(() {
                                        _inlineColorHex = hex;
                                        _showInlinePalette = false;
                                      });
                                    },
                                    child: Container(
                                      width: 26,
                                      height: 26,
                                      decoration: BoxDecoration(
                                        color: col,
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: isSelected
                                              ? const Color(0xFF2563EB)
                                              : const Color(0xFFE2E8F0),
                                          width: isSelected ? 2 : 1,
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 28),

          // ─── Filter Tabs Row ─────────────────────────────────────────────
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _filterTabs.map((tab) {
                final isSelected = _selectedFilter == tab;
                return Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: InkWell(
                    onTap: () {
                      setState(() => _selectedFilter = tab);
                      notesProvider.setFilter(tab);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF2563EB)
                            : (isDark ? const Color(0xFF1E293B) : Colors.white),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF2563EB)
                              : (isDark
                                    ? const Color(0xFF334155)
                                    : const Color(0xFFE2E8F0)),
                        ),
                      ),
                      child: Text(
                        tab,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: isSelected
                              ? Colors.white
                              : (isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF475569)),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 24),

          // ─── Notes State Display (Loading / Error / Empty / Grid) ────────
          if (notesProvider.isLoading && notesProvider.notes.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 48),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Loading notes...',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (notesProvider.hasError && notesProvider.notes.isEmpty)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 40,
                      color: Colors.redAccent.withValues(alpha: 0.8),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      notesProvider.errorMessage ?? 'Unable to load notes',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF475569),
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => notesProvider.fetchNotes(
                        allApps: true,
                        forceRefresh: true,
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            )
          else if (filteredNotes.isEmpty)
            Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 460),
                margin: const EdgeInsets.symmetric(vertical: 28),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: _selectedFilter == 'Archived'
                            ? const Color(0xFF64748B).withValues(alpha: 0.12)
                            : const Color(0xFFFEF3C7),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _selectedFilter == 'Archived'
                            ? Icons.inventory_2_outlined
                            : Icons.auto_awesome_rounded,
                        size: 28,
                        color: _selectedFilter == 'Archived'
                            ? const Color(0xFF64748B)
                            : const Color(0xFFF59E0B),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _selectedFilter == 'Archived'
                          ? 'No archived notes'
                          : 'A blank canvas',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _selectedFilter == 'Archived'
                          ? 'Notes you archive will appear here for safekeeping.'
                          : 'Your brilliant ideas, tasks, and thoughts in $_selectedFilter will appear here once you create them.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                    if (_selectedFilter != 'Archived') ...[
                      const SizedBox(height: 20),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          ActionChip(
                            avatar: const Icon(
                              Icons.edit_note_rounded,
                              size: 16,
                              color: Color(0xFF2563EB),
                            ),
                            label: const Text('Quick Note'),
                            backgroundColor: isDark
                                ? const Color(0xFF0F172A)
                                : const Color(0xFFEFF6FF),
                            side: BorderSide(
                              color: const Color(0xFF2563EB)
                                  .withValues(alpha: 0.25),
                            ),
                            labelStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF2563EB),
                            ),
                            onPressed: () {
                              setState(() {
                                _isChecklistMode = false;
                                _inlineColorHex = '#BFDBFE';
                                if (_inlineTitleController.text.isEmpty) {
                                  _inlineTitleController.text = 'Quick Note';
                                }
                              });
                            },
                          ),
                          ActionChip(
                            avatar: const Icon(
                              Icons.check_box_outlined,
                              size: 16,
                              color: Color(0xFF059669),
                            ),
                            label: const Text('Checklist'),
                            backgroundColor: isDark
                                ? const Color(0xFF0F172A)
                                : const Color(0xFFECFDF5),
                            side: BorderSide(
                              color: const Color(0xFF059669)
                                  .withValues(alpha: 0.25),
                            ),
                            labelStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF059669),
                            ),
                            onPressed: () {
                              setState(() {
                                _inlineColorHex = '#BBF7D0';
                                if (_inlineTitleController.text.isEmpty) {
                                  _inlineTitleController.text = 'Task Checklist';
                                }
                              });
                              if (!_isChecklistMode) {
                                _toggleChecklistMode();
                              }
                            },
                          ),
                          ActionChip(
                            avatar: const Icon(
                              Icons.push_pin_outlined,
                              size: 16,
                              color: Color(0xFFD97706),
                            ),
                            label: const Text('Pinned Idea'),
                            backgroundColor: isDark
                                ? const Color(0xFF0F172A)
                                : const Color(0xFFFFFBEB),
                            side: BorderSide(
                              color: const Color(0xFFD97706)
                                  .withValues(alpha: 0.25),
                            ),
                            labelStyle: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFD97706),
                            ),
                            onPressed: () {
                              setState(() {
                                _inlineIsPinned = true;
                                _inlineColorHex = '#FDE68A';
                                if (_inlineTitleController.text.isEmpty) {
                                  _inlineTitleController.text = 'Pinned Idea';
                                }
                              });
                            },
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: filteredNotes.map((note) {
                return _buildNoteCard(note);
              }).toList(),
            ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildNoteCard(NoteModel note) {
    final bgColor = _parseColor(note.color);
    final isDesktop = MediaQuery.of(context).size.width >= 768;

    return InkWell(
      onTap: () => _showNoteEditDialog(note),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        width: isDesktop ? 255 : double.infinity,
        constraints: const BoxConstraints(minHeight: 175),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row: App Source Badge + Pin Icon
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildCategoryBadge(note.applicationName),
                    InkWell(
                      onTap: () async {
                        try {
                          await context.read<NotesProvider>().togglePin(note.id);
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Failed to pin note: $e'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                          }
                        }
                      },
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: Icon(
                          note.isPinned
                              ? Icons.push_pin
                              : Icons.push_pin_outlined,
                          size: 18,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Title
                Text(
                  note.displayTitle,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),

                // Content
                Text(
                  note.content,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF334155),
                    height: 1.3,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Bottom Actions Row: Palette, Archive, Trash
            Row(
              children: [
                InkWell(
                  onTap: () => _showColorPickerSheet(note),
                  borderRadius: BorderRadius.circular(6),
                  child: const Padding(
                    padding: EdgeInsets.all(3),
                    child: Icon(
                      Icons.palette_outlined,
                      size: 17,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                InkWell(
                  onTap: () async {
                    try {
                      await context.read<NotesProvider>().toggleArchive(note.id);
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Note "${note.displayTitle}" ${!note.isArchived ? "archived" : "restored"}',
                            ),
                            duration: const Duration(seconds: 1),
                          ),
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Failed to archive note: $e'),
                            backgroundColor: Colors.redAccent,
                          ),
                        );
                      }
                    }
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.all(3),
                    child: Icon(
                      note.isArchived
                          ? Icons.unarchive_outlined
                          : Icons.inventory_2_outlined,
                      size: 17,
                      color: const Color(0xFF475569),
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => _showDeleteConfirmDialog(note),
                  borderRadius: BorderRadius.circular(6),
                  child: const Padding(
                    padding: EdgeInsets.all(3),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryBadge(String category) {
    String label = category.toUpperCase();
    Widget? leadingIcon;

    if (category.toLowerCase() == 'bnx mail') {
      leadingIcon = const Padding(
        padding: EdgeInsets.only(right: 4),
        child: Icon(Icons.near_me_rounded, size: 11, color: Color(0xFF0F172A)),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingIcon != null) leadingIcon,
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Color(0xFF0F172A),
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }
}
