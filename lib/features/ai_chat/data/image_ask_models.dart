enum ImageAskMessageRole { user, assistant }

class ImageAskMessage {
  const ImageAskMessage({
    required this.id,
    required this.role,
    required this.text,
    this.streaming = false,
    this.failed = false,
    this.insufficientBalance = false,
    this.refunded = false,
    this.cost,
    this.balance,
    this.retryText,
  });

  final String id;
  final ImageAskMessageRole role;
  final String text;
  final bool streaming;
  final bool failed;
  final bool insufficientBalance;
  final bool refunded;
  final int? cost;
  final int? balance;
  final String? retryText;

  ImageAskMessage copyWith({
    String? text,
    bool? streaming,
    bool? failed,
    bool? insufficientBalance,
    bool? refunded,
    int? cost,
    int? balance,
  }) {
    return ImageAskMessage(
      id: id,
      role: role,
      text: text ?? this.text,
      streaming: streaming ?? this.streaming,
      failed: failed ?? this.failed,
      insufficientBalance: insufficientBalance ?? this.insufficientBalance,
      refunded: refunded ?? this.refunded,
      cost: cost ?? this.cost,
      balance: balance ?? this.balance,
      retryText: retryText,
    );
  }
}

class ImageAskState {
  const ImageAskState({
    this.messages = const [],
    this.sessionId,
    this.sending = false,
    this.imageError,
  });

  final List<ImageAskMessage> messages;
  final String? sessionId;
  final bool sending;
  final String? imageError;

  bool get hasAsked =>
      messages.any((item) => item.role == ImageAskMessageRole.user);

  ImageAskState copyWith({
    List<ImageAskMessage>? messages,
    String? sessionId,
    bool? sending,
    String? imageError,
  }) {
    return ImageAskState(
      messages: messages ?? this.messages,
      sessionId: sessionId ?? this.sessionId,
      sending: sending ?? this.sending,
      imageError: imageError,
    );
  }
}
