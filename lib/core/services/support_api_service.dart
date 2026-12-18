import '../api/api_client.dart';
import '../api/api_config.dart';
import '../api/api_exceptions.dart';
import '../auth/auth_storage.dart';

class SupportFaq {
  final String id;
  final String question;
  final String answer;
  final String category;

  const SupportFaq({
    required this.id,
    required this.question,
    required this.answer,
    this.category = '',
  });

  factory SupportFaq.fromJson(Map<String, dynamic> json) {
    return SupportFaq(
      id: json['id']?.toString() ?? '',
      question: json['question']?.toString() ??
          json['title']?.toString() ??
          '',
      answer: json['answer']?.toString() ??
          json['content']?.toString() ??
          json['body']?.toString() ??
          '',
      category: json['category']?.toString() ?? '',
    );
  }
}

class SupportTicket {
  final String id;
  final String category;
  final String priority;
  final String subject;
  final String message;
  final String status;
  final DateTime? createdAt;

  const SupportTicket({
    required this.id,
    required this.category,
    required this.priority,
    required this.subject,
    required this.message,
    this.status = 'Open',
    this.createdAt,
  });

  factory SupportTicket.fromJson(Map<String, dynamic> json) {
    return SupportTicket(
      id: json['id']?.toString() ?? json['ticketId']?.toString() ?? '',
      category: json['category']?.toString() ?? 'General Question',
      priority: json['priority']?.toString() ?? 'Medium',
      subject: json['subject']?.toString() ?? '',
      message: json['message']?.toString() ??
          json['description']?.toString() ??
          '',
      status: json['status']?.toString() ?? 'Open',
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())
          : null,
    );
  }
}

class SupportApiService {
  final ApiClient _apiClient;
  final AuthStorage _authStorage;

  SupportApiService({ApiClient? apiClient, AuthStorage? authStorage})
      : _apiClient = apiClient ?? ApiClient(),
        _authStorage = authStorage ?? AuthStorage();

  Future<List<SupportFaq>> getFaqs() async {
    final token = await _authStorage.getToken();
    final raw = await _apiClient.get(
      ApiConfig.supportFaqsUri,
      token: (token != null && token.trim().isNotEmpty) ? token : null,
    );
    final entries = _extractList(raw, const ['faqs', 'articles', 'data', 'items']);
    final List<SupportFaq> result = [];
    for (final entry in entries) {
      final nested = entry['items'];
      if (nested is List) {
        final groupCategory = entry['category']?.toString() ?? '';
        for (final child in nested.whereType<Map>()) {
          final map = Map<String, dynamic>.from(child);
          if ((map['category']?.toString().trim() ?? '').isEmpty &&
              groupCategory.isNotEmpty) {
            map['category'] = groupCategory;
          }
          result.add(SupportFaq.fromJson(map));
        }
      } else {
        result.add(SupportFaq.fromJson(entry));
      }
    }
    return result;
  }

  Future<List<SupportTicket>> getTickets() async {
    final token = await _authStorage.getToken();
    if (token == null || token.trim().isEmpty) {
      throw const UnauthorizedException('Please sign in to view your support requests.');
    }
    final raw = await _apiClient.get(
      ApiConfig.supportTicketsUri,
      token: token,
    );
    final items = _extractList(raw, const ['tickets', 'data', 'items']);
    return items.map(SupportTicket.fromJson).toList();
  }

  Future<SupportTicket> createTicket({
    required String category,
    required String priority,
    required String subject,
    required String message,
  }) async {
    final token = await _authStorage.getToken();
    if (token == null || token.trim().isEmpty) {
      throw const UnauthorizedException('Please sign in to submit a support request.');
    }
    final raw = await _apiClient.post(
      ApiConfig.supportTicketsUri,
      token: token,
      body: {
        'category': category,
        'priority': priority,
        'subject': subject.trim(),
        'message': message.trim(),
      },
    );
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      if (map['success'] == false) {
        throw ApiException(
          map['message']?.toString() ?? 'Failed to submit support request.',
        );
      }
      final payload = map['data'] is Map
          ? Map<String, dynamic>.from(map['data'] as Map)
          : (map['ticket'] is Map
              ? Map<String, dynamic>.from(map['ticket'] as Map)
              : map);
      if (payload.containsKey('subject') || payload.containsKey('id')) {
        return SupportTicket.fromJson(payload);
      }
    }
    return SupportTicket(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      category: category,
      priority: priority,
      subject: subject.trim(),
      message: message.trim(),
      createdAt: DateTime.now(),
    );
  }

  List<Map<String, dynamic>> _extractList(dynamic raw, List<String> keys) {
    if (raw is List) {
      return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (raw is Map) {
      final map = Map<String, dynamic>.from(raw);
      for (final k in keys) {
        final v = map[k];
        if (v is List) {
          return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
        if (v is Map) {
          for (final nestedKey in keys) {
            final nv = v[nestedKey];
            if (nv is List) {
              return nv
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList();
            }
          }
        }
      }
    }
    return [];
  }
}
