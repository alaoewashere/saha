import 'dart:async';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'customer_avatars.dart';
import 'repository.dart';

class AvatarSelectionScreen extends StatefulWidget {
  const AvatarSelectionScreen({
    super.key,
    required this.repository,
    required this.initialAvatarId,
  });

  final DiscoveryRepository repository;
  final String? initialAvatarId;

  @override
  State<AvatarSelectionScreen> createState() => _AvatarSelectionScreenState();
}

class _AvatarSelectionScreenState extends State<AvatarSelectionScreen> {
  late String? _selectedAvatarId = widget.initialAvatarId;
  late String? _savedAvatarId = widget.initialAvatarId;
  bool _loadingProfile = true;
  bool _loadFailed = false;
  bool _saving = false;
  bool _saveFailed = false;
  String? _userId;
  int _loadRequest = 0;
  StreamSubscription<dynamic>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _userId = _authenticatedUserId;
    final repository = widget.repository;
    if (repository is SupabaseDiscoveryRepository) {
      _authSubscription = repository.client.auth.onAuthStateChange.listen((_) {
        _handleAuthChange();
      });
    }
    _loadProfileAvatar();
  }

  String? get _authenticatedUserId =>
      widget.repository is SupabaseDiscoveryRepository
      ? (widget.repository as SupabaseDiscoveryRepository)
            .client
            .auth
            .currentUser
            ?.id
      : null;

  void _handleAuthChange() {
    final currentUserId = _authenticatedUserId;
    if (currentUserId == _userId) return;
    _userId = currentUserId;
    _loadRequest++;
    if (currentUserId == null || !widget.repository.signedIn) {
      setState(() {
        _selectedAvatarId = null;
        _savedAvatarId = null;
        _loadingProfile = false;
        _loadFailed = false;
        _saving = false;
        _saveFailed = false;
      });
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _selectedAvatarId = null;
      _savedAvatarId = null;
      _loadingProfile = true;
      _loadFailed = false;
      _saving = false;
      _saveFailed = false;
    });
    _loadProfileAvatar();
  }

  Future<void> _loadProfileAvatar() async {
    final request = ++_loadRequest;
    final requestedUserId = _userId;
    setState(() {
      _loadingProfile = true;
      _loadFailed = false;
    });
    try {
      final avatarId = await widget.repository.customerAvatarId();
      if (!mounted ||
          request != _loadRequest ||
          requestedUserId != _userId ||
          (_authenticatedUserId != null &&
              requestedUserId != _authenticatedUserId)) {
        return;
      }
      setState(() {
        _selectedAvatarId = avatarId;
        _savedAvatarId = avatarId;
        _loadingProfile = false;
      });
    } catch (_) {
      if (!mounted || request != _loadRequest || requestedUserId != _userId) {
        return;
      }
      setState(() {
        _loadingProfile = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _saveSelection() async {
    final avatarId = _selectedAvatarId;
    if (avatarId == null || !widget.repository.signedIn || _saving) return;
    final savingUserId = _userId;
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      await widget.repository.saveCustomerAvatarId(avatarId);
      if (!mounted) return;
      if (savingUserId != _userId ||
          (_authenticatedUserId != null &&
              savingUserId != _authenticatedUserId)) {
        return;
      }
      setState(() {
        _saving = false;
        _savedAvatarId = avatarId;
      });
      Navigator.of(context).pop(avatarId);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveFailed = true;
      });
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = CustomerAvatars.byId(_selectedAvatarId);
    final disableAnimations = MediaQuery.of(context).disableAnimations;
    final avatarBackdrop = theme.brightness == Brightness.dark
        ? Colors.white
        : Colors.black;

    return Scaffold(
      appBar: AppBar(title: Text(t.chooseAvatar)),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        20,
                        12,
                        20,
                        16,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            t.chooseAvatarDescription,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 18),
                          Text(
                            t.avatarPreview,
                            style: theme.textTheme.labelLarge,
                          ),
                          const SizedBox(height: 8),
                          AnimatedContainer(
                            duration: disableAnimations
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Center(
                              child: Container(
                                width: 84,
                                height: 84,
                                decoration: BoxDecoration(
                                  color: avatarBackdrop,
                                  shape: BoxShape.circle,
                                ),
                                child: selected == null
                                    ? Icon(
                                        Icons.person_outline_rounded,
                                        size: 38,
                                        color:
                                            theme.brightness == Brightness.dark
                                            ? Colors.black
                                            : Colors.white,
                                      )
                                    : ClipOval(
                                        child: Image.asset(
                                          selected.assetPath,
                                          key: const ValueKey(
                                            'avatar-preview-image',
                                          ),
                                          fit: BoxFit.contain,
                                          filterQuality: FilterQuality.medium,
                                          errorBuilder:
                                              (
                                                context,
                                                error,
                                                stackTrace,
                                              ) => Icon(
                                                Icons.person_outline_rounded,
                                                size: 38,
                                                color: scheme.onSurfaceVariant,
                                              ),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                          if (_loadingProfile) ...[
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(child: Text(t.avatarLoading)),
                              ],
                            ),
                          ],
                          if (_loadFailed) ...[
                            const SizedBox(height: 12),
                            _AvatarMessage(
                              message: t.avatarLoadError,
                              actionLabel: t.retry,
                              onPressed: _loadProfileAvatar,
                            ),
                          ],
                          if (_saveFailed) ...[
                            const SizedBox(height: 12),
                            _AvatarMessage(
                              message: t.avatarSaveError,
                              actionLabel: t.retry,
                              onPressed: _saveSelection,
                            ),
                          ],
                          const SizedBox(height: 18),
                        ],
                      ),
                    ),
                  ),
                  SliverLayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.crossAxisExtent;
                      final columns = width < 360
                          ? 3
                          : width < 560
                          ? 4
                          : 6;
                      return SliverPadding(
                        padding: const EdgeInsetsDirectional.fromSTEB(
                          20,
                          0,
                          20,
                          24,
                        ),
                        sliver: SliverGrid.builder(
                          itemCount: CustomerAvatars.all.length,
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: columns,
                                crossAxisSpacing: 12,
                                mainAxisSpacing: 12,
                                childAspectRatio: .94,
                              ),
                          itemBuilder: (context, index) {
                            final avatar = CustomerAvatars.all[index];
                            final isSelected = avatar.id == _selectedAvatarId;
                            return Semantics(
                              button: true,
                              selected: isSelected,
                              label: t.profilePicture,
                              child: InkWell(
                                key: ValueKey('avatar-option-${avatar.id}'),
                                borderRadius: BorderRadius.circular(20),
                                onTap: () => setState(() {
                                  _selectedAvatarId = avatar.id;
                                  _saveFailed = false;
                                }),
                                child: AnimatedScale(
                                  scale: isSelected ? 1 : .97,
                                  duration: disableAnimations
                                      ? Duration.zero
                                      : const Duration(milliseconds: 150),
                                  curve: Curves.easeOut,
                                  child: AnimatedContainer(
                                    duration: disableAnimations
                                        ? Duration.zero
                                        : const Duration(milliseconds: 150),
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: isSelected
                                            ? scheme.primary
                                            : scheme.outlineVariant,
                                        width: isSelected ? 2.5 : 1,
                                      ),
                                    ),
                                    child: Stack(
                                      children: [
                                        Positioned.fill(
                                          child: ExcludeSemantics(
                                            child: Image.asset(
                                              avatar.assetPath,
                                              key: ValueKey(
                                                'avatar-image-${avatar.id}',
                                              ),
                                              fit: BoxFit.contain,
                                              filterQuality:
                                                  FilterQuality.medium,
                                              errorBuilder:
                                                  (
                                                    context,
                                                    error,
                                                    stackTrace,
                                                  ) => Icon(
                                                    Icons
                                                        .person_outline_rounded,
                                                    color:
                                                        scheme.onSurfaceVariant,
                                                  ),
                                            ),
                                          ),
                                        ),
                                        if (isSelected)
                                          PositionedDirectional(
                                            top: 0,
                                            end: 0,
                                            child: Container(
                                              width: 26,
                                              height: 26,
                                              decoration: BoxDecoration(
                                                color: scheme.primary,
                                                shape: BoxShape.circle,
                                              ),
                                              child: Icon(
                                                Icons.check_rounded,
                                                size: 17,
                                                color: scheme.onPrimary,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed:
                      _saving ||
                          _loadingProfile ||
                          !widget.repository.signedIn ||
                          _selectedAvatarId == null ||
                          _selectedAvatarId == _savedAvatarId
                      ? null
                      : _saveSelection,
                  child: _saving
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Text(t.pleaseWait),
                          ],
                        )
                      : Text(t.saveAvatar),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AvatarMessage extends StatelessWidget {
  const _AvatarMessage({
    required this.message,
    required this.actionLabel,
    required this.onPressed,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
          TextButton(onPressed: onPressed, child: Text(actionLabel)),
        ],
      ),
    );
  }
}
