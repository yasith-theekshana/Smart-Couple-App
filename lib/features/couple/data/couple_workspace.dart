const workspaceCurrencies = ['LKR', 'USD', 'EUR', 'GBP', 'CAD', 'AUD', 'INR'];
const maxWorkspaceNameLength = 60;

class CoupleWorkspace {
  CoupleWorkspace({
    required this.id,
    required this.name,
    required this.createdBy,
    required List<String> memberIds,
    required this.currency,
    this.createdAt,
    this.updatedAt,
  }) : memberIds = List.unmodifiable(memberIds);

  final String id;
  final String name;
  final String createdBy;
  final List<String> memberIds;
  final String currency;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  int get memberCount => memberIds.length;
  bool get isFull => memberCount >= 2;
  bool get hasPartner => memberCount == 2;
  bool isCreator(String uid) => createdBy == uid;
  bool hasMember(String uid) => memberIds.contains(uid);
}
