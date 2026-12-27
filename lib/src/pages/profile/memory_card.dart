import 'dart:convert';

import 'package:ai_chat/src/config/app_config.dart';
import 'package:ai_chat/src/data/services/api_endpoint_manager.dart';
import 'package:ai_chat/src/data/services/auth_service.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'shared/profile_shared_widgets.dart';

class _MemoryEntry {
  final int id;
  final String category;
  final String content;

  const _MemoryEntry({
    required this.id,
    required this.category,
    required this.content,
  });
}

class MemoryCard extends StatefulWidget {
  const MemoryCard({super.key});

  @override
  State<MemoryCard> createState() => _MemoryCardState();
}

class _MemoryCardState extends State<MemoryCard> {
  static const Map<String, String> _categoryLabels = {
    'general': 'Общее',
    'personal': 'Личное',
    'preference': 'Предпочтения',
    'work': 'Работа',
    'note': 'Заметка',
  };

  List<_MemoryEntry> _memories = [];
  bool _isLoading = true;
  String? _error;

  String? _resolveMemoryBaseUrl() {
    final base = AppConfig.memoryBaseUrl;
    if (base == 'URL_NOT_FOUND') return null;
    return base;
  }

  Map<String, String> _headers({bool jsonBody = false}) {
    final authHeader = AuthService.authorizationHeader;
    return {
      if (jsonBody) 'Content-Type': 'application/json',
      'Authorization': ?authHeader,
    };
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadMemories();
    });
  }

  String _extractDetail(http.Response resp, String fallbackLabel) {
    try {
      final decoded = json.decode(resp.body);
      if (decoded is Map && decoded['detail'] != null) {
        final d = decoded['detail'].toString().trim();
        if (d.isNotEmpty) return d;
      }
    } catch (_) {}
    return '$fallbackLabel (${resp.statusCode})';
  }

  Future<void> _loadMemories() async {
    final userId = context.read<AuthService>().userId;
    final baseUrl = _resolveMemoryBaseUrl();
    if (userId == null || baseUrl == null) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Сервер памяти не настроен.';
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    try {
      await AuthService.ensureAuthorizationHeader();
      final resp = await ApiEndpointManager.instance.runHttp(
        (uri) => http.get(uri, headers: _headers()),
        Uri.parse('$baseUrl/$userId'),
        primaryTimeout: const Duration(seconds: 12),
        fallbackTimeout: const Duration(seconds: 12),
      );

      if (!mounted) return;

      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        final list = (data['memories'] as List? ?? []);
        final items = <_MemoryEntry>[];
        for (final raw in list) {
          if (raw is Map) {
            items.add(
              _MemoryEntry(
                id: (raw['id'] as num).toInt(),
                category: raw['category']?.toString() ?? 'general',
                content: raw['content']?.toString() ?? '',
              ),
            );
          }
        }
        setState(() {
          _memories = items;
          _isLoading = false;
        });
      } else {
        setState(() {
          _error = _extractDetail(resp, 'Ошибка загрузки');
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Не удалось подключиться к серверу.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _createMemory(String content, String category) async {
    final userId = context.read<AuthService>().userId;
    final baseUrl = _resolveMemoryBaseUrl();
    if (userId == null || baseUrl == null) return;

    try {
      final resp = await ApiEndpointManager.instance.runHttp(
        (uri) => http.post(
          uri,
          headers: _headers(jsonBody: true),
          body: json.encode({'content': content, 'category': category}),
        ),
        Uri.parse('$baseUrl/$userId'),
        primaryTimeout: const Duration(seconds: 12),
        fallbackTimeout: const Duration(seconds: 12),
      );

      if (!mounted) return;

      if (resp.statusCode == 200) {
        final data = json.decode(resp.body);
        final raw = data['memory'];
        if (raw is Map) {
          final created = _MemoryEntry(
            id: (raw['id'] as num).toInt(),
            category: raw['category']?.toString() ?? category,
            content: raw['content']?.toString() ?? content,
          );
          setState(() {
            final existingIdx = _memories.indexWhere((m) => m.id == created.id);
            if (existingIdx != -1) {
              _memories[existingIdx] = created;
            } else {
              _memories.add(created);
            }
          });
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_extractDetail(resp, 'Не удалось добавить'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ошибка сети при добавлении')),
        );
      }
    }
  }

  Future<void> _updateMemory(
    _MemoryEntry entry,
    String newContent,
    String newCategory,
  ) async {
    final userId = context.read<AuthService>().userId;
    final baseUrl = _resolveMemoryBaseUrl();
    if (userId == null || baseUrl == null) return;

    try {
      final resp = await ApiEndpointManager.instance.runHttp(
        (uri) => http.put(
          uri,
          headers: _headers(jsonBody: true),
          body: json.encode({
            'content': newContent,
            'category': newCategory,
          }),
        ),
        Uri.parse('$baseUrl/$userId/${entry.id}'),
        primaryTimeout: const Duration(seconds: 12),
        fallbackTimeout: const Duration(seconds: 12),
      );

      if (!mounted) return;

      if (resp.statusCode == 200) {
        setState(() {
          final idx = _memories.indexWhere((m) => m.id == entry.id);
          if (idx != -1) {
            _memories[idx] = _MemoryEntry(
              id: entry.id,
              category: newCategory,
              content: newContent,
            );
          }
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_extractDetail(resp, 'Не удалось обновить'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ошибка сети при сохранении')),
        );
      }
    }
  }

  Future<void> _deleteMemory(_MemoryEntry entry) async {
    final userId = context.read<AuthService>().userId;
    final baseUrl = _resolveMemoryBaseUrl();
    if (userId == null || baseUrl == null) return;

    try {
      final resp = await ApiEndpointManager.instance.runHttp(
        (uri) => http.delete(uri, headers: _headers()),
        Uri.parse('$baseUrl/$userId/${entry.id}'),
        primaryTimeout: const Duration(seconds: 12),
        fallbackTimeout: const Duration(seconds: 12),
      );

      if (!mounted) return;

      if (resp.statusCode == 200) {
        setState(() {
          _memories.removeWhere((m) => m.id == entry.id);
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_extractDetail(resp, 'Не удалось удалить'))),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ошибка сети при удалении')),
        );
      }
    }
  }

  Future<void> _showMemoryDialog({_MemoryEntry? existing}) async {
    final controller = TextEditingController(text: existing?.content ?? '');
    var selectedCategory = _categoryLabels.containsKey(existing?.category)
        ? existing!.category
        : 'general';

    final result = await showDialog<({String content, String category})>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(
                existing == null ? 'Добавить в память' : 'Редактировать память',
              ),
              content: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: controller,
                      autofocus: true,
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        hintText: 'Например: мой сервер на Ryzen 9 6900HX...',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCategory,
                      decoration: const InputDecoration(
                        labelText: 'Категория',
                      ),
                      items: _categoryLabels.entries
                          .map(
                            (e) => DropdownMenuItem<String>(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedCategory = val);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text('Отмена'),
                ),
                FilledButton(
                  onPressed: () {
                    final text = controller.text.trim();
                    if (text.isEmpty) return;
                    Navigator.pop(
                      dialogCtx,
                      (content: text, category: selectedCategory),
                    );
                  },
                  child: const Text('Сохранить'),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();
    if (result == null) return;

    if (existing == null) {
      await _createMemory(result.content, result.category);
    } else {
      await _updateMemory(existing, result.content, result.category);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ProfileSectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
                Row(
                  children: [
                    const Expanded(
                      child: CardHeader(
                        icon: Icons.psychology_alt_outlined,
                        title: 'Память Пиксельки',
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_rounded, size: 22),
                      tooltip: 'Добавить запись',
                      onPressed: _isLoading ? null : () => _showMemoryDialog(),
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      tooltip: 'Обновить',
                      onPressed: _isLoading ? null : _loadMemories,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Факты, которые Пикселька запомнила о вас между чатами.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if (_isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  )
                else if (_memories.isEmpty)
                  Text(
                    'Пока пусто. Нажмите «+» выше или напишите в чате «Запомни, что...».',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  Column(
                    children: _memories.map((entry) {
                      final isDark = theme.brightness == Brightness.dark;
                      final catLabel =
                          _categoryLabels[entry.category] ?? entry.category;
                      final catColor = switch (entry.category) {
                        'preference' => isDark
                            ? ObsidianColors.lavender
                            : ObsidianColors.primaryDeep,
                        'personal' => isDark
                            ? ObsidianColors.emeraldDark
                            : ObsidianColors.emeraldLight,
                        'work' => isDark
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF0284C7),
                        'note' => isDark
                            ? ObsidianColors.tealDark
                            : ObsidianColors.tealLight,
                        _ => theme.colorScheme.onSurfaceVariant,
                      };

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.black
                              : const Color(0xFFFAFBFD),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? const Color(0x24FFFFFF)
                                : const Color(0x1A18182A),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () =>
                                    _showMemoryDialog(existing: entry),
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 2),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.content,
                                        style: theme.textTheme.bodyMedium,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        catLabel,
                                        style:
                                            theme.textTheme.bodySmall?.copyWith(
                                          color: catColor,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 11.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.edit_outlined,
                                size: 19,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              tooltip: 'Редактировать',
                              onPressed: () =>
                                  _showMemoryDialog(existing: entry),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                                color: theme.colorScheme.error,
                              ),
                              tooltip: 'Удалить',
                              onPressed: () => _deleteMemory(entry),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
              ],
            ),
    );
  }
}