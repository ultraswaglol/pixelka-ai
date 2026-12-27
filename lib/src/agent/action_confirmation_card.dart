import 'package:ai_chat/src/agent/client_tool_registry.dart';
import 'package:ai_chat/src/models/agent_event.dart';
import 'package:ai_chat/src/widgets/obsidian_surface.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class ActionConfirmationCard extends StatefulWidget {
  final ClientActionItem actionItem;
  final ValueChanged<ClientActionItem>? onUpdated;
  final ClientActionItem Function(ClientActionItem item)? resolveAction;
  final void Function(ClientActionItem item, ClientActionResult result)?
      onExecuted;

  const ActionConfirmationCard({
    super.key,
    required this.actionItem,
    this.onUpdated,
    this.resolveAction,
    this.onExecuted,
  });

  @override
  State<ActionConfirmationCard> createState() => _ActionConfirmationCardState();
}

class _ActionConfirmationCardState extends State<ActionConfirmationCard> {
  late String _status;
  String? _resultMessage;
  String? _output;
  bool _isRunning = false;
  bool _outputExpanded = false;

  @override
  void initState() {
    super.initState();
    _status = widget.actionItem.status;
    _resultMessage = widget.actionItem.resultMessage;
    _output = widget.actionItem.output;
  }

  @override
  void didUpdateWidget(covariant ActionConfirmationCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldItem = oldWidget.actionItem;
    final newItem = widget.actionItem;
    if (oldItem.id != newItem.id ||
        oldItem.status != newItem.status ||
        oldItem.resultMessage != newItem.resultMessage ||
        oldItem.output != newItem.output) {
      _status = newItem.status;
      _resultMessage = newItem.resultMessage;
      _output = newItem.output;
      if (oldItem.id != newItem.id) {
        _outputExpanded = false;
      }
    }
  }

  IconData _iconForAction(String action) {
    switch (action) {
      case 'manage_files':
        return Icons.folder_open_rounded;
      case 'process_image':
        return Icons.tune_rounded;
      case 'manage_archive':
        return Icons.folder_zip_outlined;
      case 'run_command':
        return Icons.terminal_rounded;
      case 'get_device_status':
        return Icons.devices_outlined;
      case 'check_network':
        return Icons.network_check_rounded;
      case 'set_alarm':
        return Icons.alarm_rounded;
      case 'set_timer':
        return Icons.timer_outlined;
      case 'create_calendar_event':
        return Icons.event_rounded;
      case 'create_reminder':
        return Icons.notifications_active_outlined;
      case 'open_maps':
        return Icons.map_outlined;
      case 'draft_email':
        return Icons.email_outlined;
      case 'draft_sms':
        return Icons.sms_outlined;
      case 'open_url':
        return Icons.open_in_new_rounded;
      case 'toggle_flashlight':
        final enabled = widget.actionItem.params['enabled'] != false;
        return enabled
            ? Icons.flashlight_on_rounded
            : Icons.flashlight_off_rounded;
      default:
        return Icons.touch_app_outlined;
    }
  }

  Future<void> _handleExecute() async {
    if (_isRunning) return;
    final isFirstOrRetry = _status == 'pending' || _status == 'error';
    setState(() => _isRunning = true);

    final resolvedItem = widget.resolveAction != null
        ? widget.resolveAction!(widget.actionItem)
        : widget.actionItem;

    final result = await ClientToolRegistry.execute(resolvedItem);
    if (!mounted) return;

    final nextStatus = result.ok ? 'executed' : 'error';
    final updated = widget.actionItem.copyWith(
      status: nextStatus,
      resultMessage: result.message,
      output: result.output,
    );

    setState(() {
      _isRunning = false;
      _status = nextStatus;
      _resultMessage = result.message;
      _output = result.output;
    });

    widget.onUpdated?.call(updated);

    if (isFirstOrRetry) {
      widget.onExecuted?.call(updated, result);
    }
  }

  void _handleCancel() {
    setState(() {
      _status = 'cancelled';
      _resultMessage = 'Отменено пользователем';
    });
    widget.onUpdated?.call(
      widget.actionItem.copyWith(
        status: 'cancelled',
        resultMessage: 'Отменено пользователем',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final item = widget.actionItem;
    final isCommand = item.action == 'run_command';
    final commandText = (item.params['command'] ?? item.subtitle).toString();

    final successColor =
        isDark ? ObsidianColors.emeraldDark : ObsidianColors.emeraldLight;
    final linkColor =
        isDark ? ObsidianColors.lavender : ObsidianColors.primaryDeep;
    final variant = _status == 'executed'
        ? ObsidianVariant.success
        : _status == 'error'
            ? ObsidianVariant.error
            : _status == 'cancelled'
                ? ObsidianVariant.neutral
                : ObsidianVariant.accent;

    final termBg = isDark ? const Color(0xFF040406) : const Color(0xFFFAFBFD);
    final termBorder =
        isDark ? const Color(0x1EFFFFFF) : const Color(0x1A18182A);

    return ObsidianSurface(
      variant: variant,
      borderRadius: BorderRadius.circular(18),
      glowAlignment: const Alignment(-0.75, -1.0),
      margin: const EdgeInsets.only(top: 10, bottom: 4),
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  _iconForAction(item.action),
                  size: 20,
                  color: _status == 'executed'
                      ? successColor
                      : _status == 'error'
                          ? theme.colorScheme.error
                          : theme.colorScheme.onSurface.withAlpha(225),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        height: 1.25,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    if (!isCommand && item.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 12.2,
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (isCommand && commandText.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: termBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: termBorder),
              ),
              child: SelectionArea(
                child: Text(
                  '\$ $commandText',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    color: isDark
                        ? const Color(0xFFA7F3D0)
                        : const Color(0xFF065F46),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (_isRunning)
            Row(
              children: [
                SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Выполняю...',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            )
          else if (_status == 'pending')
            Row(
              children: [
                ObsidianPrimaryButton(
                  onPressed: _handleExecute,
                  borderRadius: BorderRadius.circular(11),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 6.5,
                  ),
                  child: const Text('Выполнить'),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: _handleCancel,
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.onSurfaceVariant,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text(
                    'Отмена',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                Icon(
                  _status == 'executed'
                      ? Icons.check_circle_outline_rounded
                      : _status == 'cancelled'
                          ? Icons.cancel_outlined
                          : Icons.info_outline_rounded,
                  size: 16,
                  color: _status == 'executed'
                      ? successColor
                      : _status == 'cancelled'
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.error,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _resultMessage ??
                        (_status == 'executed' ? 'Выполнено' : 'Отменено'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: _status == 'executed'
                          ? successColor
                          : _status == 'cancelled'
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _handleExecute,
                  style: TextButton.styleFrom(
                    foregroundColor: linkColor,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    _status == 'executed'
                        ? 'Ещё раз'
                        : _status == 'cancelled'
                            ? 'Выполнить'
                            : 'Повторить',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          if (_output != null && _output!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _outputExpanded = !_outputExpanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      _outputExpanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _outputExpanded ? 'Скрыть вывод' : 'Показать вывод',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        Clipboard.setData(ClipboardData(text: _output!));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Вывод скопирован'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.copy_rounded,
                              size: 14,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Копировать',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_outputExpanded)
              Container(
                width: double.infinity,
                constraints: const BoxConstraints(maxHeight: 200),
                margin: const EdgeInsets.only(top: 4),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: termBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: termBorder),
                ),
                child: SingleChildScrollView(
                  child: SelectionArea(
                    child: Text(
                      _output!,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        height: 1.4,
                        color: isDark
                            ? const Color(0xFFE2E8F0)
                            : const Color(0xFF1F2937),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}