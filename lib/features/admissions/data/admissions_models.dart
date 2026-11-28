class AdmissionsLead {
  const AdmissionsLead({
    required this.id,
    required this.name,
    required this.guardian,
    required this.mobile,
    required this.source,
    required this.campus,
    required this.subject,
    required this.stage,
    required this.intent,
    required this.owner,
    required this.nextFollowUp,
    required this.createdAt,
    required this.tags,
    required this.note,
    required this.communications,
  });

  factory AdmissionsLead.fromJson(Map<String, dynamic> json) {
    return AdmissionsLead(
      id: _text(json['id']),
      name: _text(json['name']),
      guardian: _text(json['guardian']),
      mobile: _text(json['mobile']),
      source: _text(json['source']),
      campus: _text(json['campus']),
      subject: _text(json['subject']),
      stage: _text(json['stage'], 'new'),
      intent: _text(json['intent'], '待了解'),
      owner: _text(json['owner']),
      nextFollowUp: _text(json['nextFollowUp']),
      createdAt: _text(json['createdAt']),
      tags: _texts(json['tags']),
      note: _text(json['note']),
      communications: (json['communications'] is List)
          ? (json['communications'] as List)
              .whereType<Map>()
              .map((item) => AdmissionsCommunication.fromJson(
                    Map<String, dynamic>.from(item),
                  ))
              .toList()
          : const <AdmissionsCommunication>[],
    );
  }

  final String id;
  final String name;
  final String guardian;
  final String mobile;
  final String source;
  final String campus;
  final String subject;
  final String stage;
  final String intent;
  final String owner;
  final String nextFollowUp;
  final String createdAt;
  final List<String> tags;
  final String note;
  final List<AdmissionsCommunication> communications;

  int get communicationCount => communications.length;
  bool get canCommunicate => communicationCount < 3 && stage != 'won' && stage != 'invalid';

  AdmissionsLead copyWith({
    String? stage,
    String? intent,
    String? nextFollowUp,
    String? note,
    List<AdmissionsCommunication>? communications,
  }) {
    return AdmissionsLead(
      id: id,
      name: name,
      guardian: guardian,
      mobile: mobile,
      source: source,
      campus: campus,
      subject: subject,
      stage: stage ?? this.stage,
      intent: intent ?? this.intent,
      owner: owner,
      nextFollowUp: nextFollowUp ?? this.nextFollowUp,
      createdAt: createdAt,
      tags: tags,
      note: note ?? this.note,
      communications: communications ?? this.communications,
    );
  }
}

class AdmissionsCommunication {
  const AdmissionsCommunication({
    required this.round,
    required this.purpose,
    required this.summary,
    required this.outcome,
    required this.createdAt,
    required this.nextAction,
  });

  factory AdmissionsCommunication.fromJson(Map<String, dynamic> json) {
    return AdmissionsCommunication(
      round: _number(json['round']),
      purpose: _text(json['purpose']),
      summary: _text(json['summary']),
      outcome: _text(json['outcome']),
      createdAt: _text(json['createdAt']),
      nextAction: _text(json['nextAction']),
    );
  }

  final int round;
  final String purpose;
  final String summary;
  final String outcome;
  final String createdAt;
  final String nextAction;
}

class AdmissionsOverview {
  const AdmissionsOverview({
    required this.leads,
    required this.total,
    required this.newCount,
    required this.followingCount,
    required this.visitCount,
    required this.wonCount,
    required this.overdueCount,
    required this.bySource,
    required this.byStage,
  });

  factory AdmissionsOverview.fromJson(Map<String, dynamic> json) {
    final rawLeads = json['leads'];
    return AdmissionsOverview(
      leads: rawLeads is List
          ? rawLeads
              .whereType<Map>()
              .map((item) => AdmissionsLead.fromJson(Map<String, dynamic>.from(item)))
              .toList()
          : const <AdmissionsLead>[],
      total: _number(json['total']),
      newCount: _number(json['newCount']),
      followingCount: _number(json['followingCount']),
      visitCount: _number(json['visitCount']),
      wonCount: _number(json['wonCount']),
      overdueCount: _number(json['overdueCount']),
      bySource: _numberMap(json['bySource']),
      byStage: _numberMap(json['byStage']),
    );
  }

  final List<AdmissionsLead> leads;
  final int total;
  final int newCount;
  final int followingCount;
  final int visitCount;
  final int wonCount;
  final int overdueCount;
  final Map<String, int> bySource;
  final Map<String, int> byStage;
}

String _text(Object? value, [String fallback = '']) =>
    value?.toString().trim().isNotEmpty == true ? value.toString().trim() : fallback;

int _number(Object? value) => value is num ? value.toInt() : int.tryParse('$value') ?? 0;

List<String> _texts(Object? value) => value is List ? value.map((item) => '$item').toList() : const [];

Map<String, int> _numberMap(Object? value) => value is Map
    ? value.map((key, item) => MapEntry('$key', _number(item)))
    : const {};
