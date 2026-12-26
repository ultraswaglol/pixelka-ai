sealed class AgentEvent {
  const AgentEvent();
}

class ThinkingEvent extends AgentEvent {
  final String text;
  const ThinkingEvent(this.text);
}

class TextDeltaEvent extends AgentEvent {
  final String text;
  const TextDeltaEvent(this.text);
}

class ToolStartEvent extends AgentEvent {
  final String id;
  final String name;
  final String label;
  final Map<String, dynamic> args;

  const ToolStartEvent({
    required this.id,
    required this.name,
    required this.label,
    this.args = const {},
  });
}

class ToolEndEvent extends AgentEvent {
  final String id;
  final String name;
  final String label;
  final String summary;
  final bool ok;

  const ToolEndEvent({
    required this.id,
    required this.name,
    required this.label,
    required this.summary,
    required this.ok,
  });
}

class ClientActionEvent extends AgentEvent {
  final String id;
  final String action;
  final String title;
  final String subtitle;
  final Map<String, dynamic> params;
  final bool requiresConfirmation;
  final bool awaitsResult;
  final String? runId;
  final String? callId;

  const ClientActionEvent({
    required this.id,
    required this.action,
    required this.title,
    this.subtitle = '',
    this.params = const {},
    this.requiresConfirmation = true,
    this.awaitsResult = false,
    this.runId,
    this.callId,
  });

  ClientActionItem toItem() => ClientActionItem(
        id: id,
        action: action,
        title: title,
        subtitle: subtitle,
        params: params,
        requiresConfirmation: requiresConfirmation,
        awaitsResult: awaitsResult,
        runId: runId,
        callId: callId,
      );
}

class AwaitingToolResultEvent extends AgentEvent {
  final String runId;
  final String callId;
  final String toolName;

  const AwaitingToolResultEvent({
    required this.runId,
    required this.callId,
    required this.toolName,
  });
}

class FileGeneratedEvent extends AgentEvent {
  final String fileName;
  final String fileUrl;

  const FileGeneratedEvent({
    required this.fileName,
    required this.fileUrl,
  });
}

class ClientActionItem {
  final String id;
  final String action;
  final String title;
  final String subtitle;
  final Map<String, dynamic> params;
  final bool requiresConfirmation;
  final bool awaitsResult;
  final String? runId;
  final String? callId;
  final String status; // 'pending' | 'executed' | 'cancelled' | 'error'
  final String? resultMessage;
  final String? output;

  const ClientActionItem({
    required this.id,
    required this.action,
    required this.title,
    this.subtitle = '',
    this.params = const {},
    this.requiresConfirmation = true,
    this.awaitsResult = false,
    this.runId,
    this.callId,
    this.status = 'pending',
    this.resultMessage,
    this.output,
  });

  ClientActionItem copyWith({
    String? status,
    String? resultMessage,
    String? output,
  }) {
    return ClientActionItem(
      id: id,
      action: action,
      title: title,
      subtitle: subtitle,
      params: params,
      requiresConfirmation: requiresConfirmation,
      awaitsResult: awaitsResult,
      runId: runId,
      callId: callId,
      status: status ?? this.status,
      resultMessage: resultMessage ?? this.resultMessage,
      output: output ?? this.output,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'action': action,
        'title': title,
        'subtitle': subtitle,
        'params': params,
        'requiresConfirmation': requiresConfirmation,
        'status': status,
        if (resultMessage != null) 'resultMessage': resultMessage,
        if (output != null) 'output': output,
      };

  factory ClientActionItem.fromJson(Map<String, dynamic> json) {
    return ClientActionItem(
      id: json['id']?.toString() ?? '',
      action: json['action']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Действие на устройстве',
      subtitle: json['subtitle']?.toString() ?? '',
      params: json['params'] is Map
          ? Map<String, dynamic>.from(json['params'] as Map)
          : const {},
      requiresConfirmation: json['requiresConfirmation'] != false,
      status: json['status']?.toString() ?? 'pending',
      resultMessage: json['resultMessage']?.toString(),
      output: json['output']?.toString(),
    );
  }
}