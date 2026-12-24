class LocalNote {
  final String id;
  final String title;
  final String body;
  final String date;
  final int colorIndex;

  LocalNote({
    required this.id,
    required this.title,
    required this.body,
    required this.date,
    this.colorIndex = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'date': date,
        'colorIndex': colorIndex,
      };

  factory LocalNote.fromJson(Map<String, dynamic> json) => LocalNote(
        id: json['id'] ?? '',
        title: json['title'] ?? '',
        body: json['body'] ?? '',
        date: json['date'] ?? '',
        colorIndex: json['colorIndex'] ?? 0,
      );
}

class ChatRoomModel {
  final String id;
  final List<String> participants;
  final Map<String, String> participantNames;
  final String lastMessageEncrypted;
  final int updatedAt;

  ChatRoomModel({
    required this.id,
    required this.participants,
    required this.participantNames,
    required this.lastMessageEncrypted,
    required this.updatedAt,
  });

  factory ChatRoomModel.fromMap(String id, Map<String, dynamic> data) {
    final rawNames = (data['participantNames'] as Map?) ?? {};
    return ChatRoomModel(
      id: id,
      participants: List<String>.from(data['participants'] ?? const []),
      participantNames: rawNames.map((k, v) => MapEntry(k.toString(), v.toString())),
      lastMessageEncrypted: (data['lastMessageEncrypted'] ?? '').toString(),
      updatedAt: (data['updatedAt'] is int) ? data['updatedAt'] as int : 0,
    );
  }
}

class ChatMessageModel {
  final String id;
  final String senderId;
  final String textEncrypted;
  final int timestamp;

  ChatMessageModel({
    required this.id,
    required this.senderId,
    required this.textEncrypted,
    required this.timestamp,
  });

  factory ChatMessageModel.fromMap(String id, Map<String, dynamic> data) {
    return ChatMessageModel(
      id: id,
      senderId: (data['senderId'] ?? '').toString(),
      textEncrypted: (data['textEncrypted'] ?? '').toString(),
      timestamp: (data['timestamp'] is int) ? data['timestamp'] as int : 0,
    );
  }
}
