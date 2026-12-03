class CustomerAvatar {
  const CustomerAvatar({required this.id, required this.assetPath});

  final String id;
  final String assetPath;
}

abstract final class CustomerAvatars {
  static const int count = 45;

  static final List<CustomerAvatar> all = List<CustomerAvatar>.unmodifiable(
    List<CustomerAvatar>.generate(count, (index) {
      final number = index + 1;
      final suffix = number.toString().padLeft(2, '0');
      return CustomerAvatar(
        id: 'avatar_$suffix',
        assetPath: 'assets/avatars/avatar_$suffix.png',
      );
    }),
  );

  static final Map<String, CustomerAvatar> _byId = {
    for (final avatar in all) avatar.id: avatar,
  };

  static CustomerAvatar? byId(String? id) => id == null ? null : _byId[id];

  static bool containsId(String id) => _byId.containsKey(id);
}
