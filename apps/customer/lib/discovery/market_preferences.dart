String marketPreferenceKey(String? userId) =>
    userId == null ? 'market' : 'market-$userId';

String cityPreferenceKey(String? userId, String market) =>
    userId == null ? 'city-$market' : 'city-$userId-$market';

String marketSetupCompletedKey(String userId) =>
    'market-setup-complete-$userId';
