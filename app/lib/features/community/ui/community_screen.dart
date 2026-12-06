// Ported from: src/components/community/CommunityScreen.tsx, src/components/community/GroupFeed.tsx (the embedded
//              global feed: `group={null} isEmbedded`)
//
// The Community tab as slivers in the shell's scroll view. Nested screens replace the feed in this order (like the
// React early returns): community block → DM lookup spinner → DM → conversations → profile → composer → single post
// → group chat → feed. A deep-link target (push / notification / user-profile overlay) resets every nested screen,
// is applied once and then consumed; a DM target resolves the sender through its public card (never the push
// payload) and falls back to the conversation list.
import 'dart:async';

import 'package:flutter/services.dart' show TextInputAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/auth.dart';
import '../../../core/i18n/i18n.dart';
import '../../../design/design.dart';
import '../../../shell/links/push_nav.dart' show CommunityDeepLinkTarget;
import '../../../shell/nav/shell_controller.dart' show scrollMemoryProvider;
import '../../../state/user_store.dart' show userStoreProvider;
import '../../../core/data/app_settings.dart' show appSettingProvider;
import '../../chat/copy/chat_copy.dart' show chatTr;
import '../../chat/dm/conversation_list_screen.dart';
import '../../chat/dm/direct_message_screen.dart';
import '../../chat/ui/chat_widgets.dart' show chatGroupScreenProvider;
import '../community_slots.dart';
import '../data/community_backend.dart';
import '../data/community_blog.dart';
import '../data/community_env.dart';
import '../data/community_social.dart';
import '../data/community_toasts.dart';
import 'community_post_feed.dart';
import '../../settings/ui/settings_ui.dart' show cssUpper;
import 'community_widgets.dart';
import 'create_post_screen.dart';
import 'single_post_view.dart';
import 'user_profile_screen.dart';

/// The nested screens of CommunityScreen (test seam, like the vi.mock'ed children of the deep-link tests).
class CommunityScreenParts {
  const CommunityScreenParts({
    this.feed,
    this.profile,
    this.composer,
    this.post,
    this.conversations,
    this.dm,
  });

  /// `<GroupFeed group={null} isEmbedded onCreatePost onUserClick view onViewChange />` (a sliver).
  final Widget Function(BuildContext context, {required VoidCallback onCreatePost, required void Function(String) onUserClick})? feed;
  final Widget Function(BuildContext context, String userId, VoidCallback onBack)? profile;
  final Widget Function(BuildContext context, VoidCallback onBack)? composer;
  final Widget Function(BuildContext context, String postId, String? commentId, VoidCallback onBack)? post;
  final Widget Function(BuildContext context, VoidCallback onBack, void Function(String userId, String name, String? avatar) onOpenChat)? conversations;
  final Widget Function(BuildContext context, String userId, String name, String? avatar, VoidCallback onBack)? dm;
}

final communityScreenPartsProvider = Provider<CommunityScreenParts>((ref) => const CommunityScreenParts());

class CommunityScreen extends ConsumerStatefulWidget {
  const CommunityScreen({super.key, this.onBack, this.onOpenNotifications, this.onEditProfile, this.deepLinkTarget, this.onDeepLinkConsumed});
  final VoidCallback? onBack;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onEditProfile;
  final CommunityDeepLinkTarget? deepLinkTarget;
  final VoidCallback? onDeepLinkConsumed;

  @override
  ConsumerState<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends ConsumerState<CommunityScreen> {
  String _activeTab = 'feed';
  String? _selectedGroupId;
  String? _openPostId;
  String? _openCommentId;
  String? _openStoryId;
  bool _showCreatePost = false;
  SharedBlog? _initialBlog;
  String? _selectedUserId;
  List<String> _profileTrail = const [];
  CommunityFeedView _feedView = CommunityFeedView.recent;
  String? _createReturnUserId;
  bool _showConversations = false;
  ({String userId, String name, String? avatar})? _dmChat;
  bool _resolvingDm = false;
  int _deepLinkKey = 0;
  void Function()? _cancelDmLookup;

  /// Artboard header search: the field is open and the (debounced) query passed to the feed (`p_search`).
  bool _searchOpen = false;
  String _search = '';
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    final target = widget.deepLinkTarget;
    if (target != null) _apply(target, initial: true);
  }

  @override
  void didUpdateWidget(CommunityScreen old) {
    super.didUpdateWidget(old);
    final target = widget.deepLinkTarget;
    if (target != null && !identical(target, old.deepLinkTarget)) _apply(target);
  }

  @override
  void dispose() {
    _cancelDmLookup?.call();
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    try {
      ref.read(scrollMemoryProvider).scrollToTop();
    } catch (_) {
      // No shell scroll container (standalone / tests).
    }
  }

  void _apply(CommunityDeepLinkTarget target, {bool initial = false}) {
    _cancelDmLookup?.call();
    _cancelDmLookup = null;
    _deepLinkKey++;
    _selectedGroupId = null;
    _selectedUserId = null;
    _profileTrail = const [];
    _feedView = CommunityFeedView.recent;
    _createReturnUserId = null;
    _showCreatePost = false;
    _initialBlog = null;
    _showConversations = false;
    _dmChat = null;
    _resolvingDm = false;
    _openPostId = null;
    _openCommentId = null;
    _openStoryId = null;
    _activeTab = 'feed';

    final blog = SharedBlog.tryParse(target.composeBlog);
    if (blog != null) {
      _initialBlog = blog;
      _showCreatePost = true;
    } else if (target.dmUserId != null || target.conversations == true) {
      _showConversations = true;
      final userId = target.dmUserId;
      if (userId != null && isUuid(userId)) {
        var cancelled = false;
        _cancelDmLookup = () => cancelled = true;
        _resolvingDm = true;
        final lower = userId.toLowerCase();
        unawaited(getPublicProfileCard(ref.read(communityBackendProvider), lower).then((card) {
          if (cancelled || !mounted || card?['user_id'] != lower) return;
          setState(() {
            _dmChat = (
              userId: '${card!['user_id']}',
              name: (card['name'] as String?)?.isNotEmpty == true ? card['name'] as String : chatTr('usedirectmessages_i_stifadeci_b6bdd6', 'İstifadəçi'),
              avatar: card['avatar_url'] as String?,
            );
            _showConversations = false;
          });
        }, onError: (Object _) {
          // An unavailable card leaves the conversations fallback visible.
        }).whenComplete(() {
          if (cancelled || !mounted) return;
          _cancelDmLookup = null;
          setState(() => _resolvingDm = false);
        }));
      }
    } else if (target.groupId != null && isUuid(target.groupId)) {
      _selectedGroupId = target.groupId;
      _activeTab = 'groups';
    } else if (target.userId != null && isUuid(target.userId)) {
      _selectedUserId = target.userId;
    } else if (target.postId != null && target.postId!.isNotEmpty) {
      _openPostId = target.postId;
      _openCommentId = (target.commentId ?? '').isEmpty ? null : target.commentId;
    } else if (target.storyId != null && target.storyId!.isNotEmpty) {
      _openStoryId = target.storyId;
    }
    if (!initial) setState(() {});
    final consumed = widget.onDeepLinkConsumed;
    if (consumed != null) scheduleMicrotask(consumed);
  }

  void _userClick(String userId) {
    setState(() {
      if (_selectedUserId != null && _selectedUserId != userId) _profileTrail = [..._profileTrail, _selectedUserId!];
      _selectedUserId = userId;
    });
    _scrollToTop();
  }

  void _profileBack() {
    setState(() {
      _selectedUserId = _profileTrail.isEmpty ? null : _profileTrail.last;
      _profileTrail = _profileTrail.isEmpty ? const [] : _profileTrail.sublist(0, _profileTrail.length - 1);
    });
    _scrollToTop();
  }

  void _openDm(String userId, String name, String? avatar) => setState(() {
        _dmChat = (userId: userId, name: name, avatar: avatar);
        _selectedUserId = null;
        _profileTrail = const [];
        _showConversations = false;
      });

  Widget _fill(Widget child) => SliverFillRemaining(hasScrollBody: true, child: child);

  @override
  Widget build(BuildContext context) {
    final parts = ref.watch(communityScreenPartsProvider);
    final block = ref.watch(activeBlockQuery).data;
    if (block != null) return SliverToBoxAdapter(child: _BlockedScreen(block: block));

    if (_resolvingDm) {
      return _fill(Semantics(
        liveRegion: true,
        label: 'status',
        child: ColoredBox(color: context.tokens.shadcn.background, child: Center(child: ARingSpinner(size: 32, width: 4, color: context.tokens.shadcn.primary))),
      ));
    }
    final dm = _dmChat;
    if (dm != null) {
      void back() => setState(() => _dmChat = null);
      return _fill(KeyedSubtree(
        key: ValueKey('dm-${dm.userId}'),
        child: parts.dm?.call(context, dm.userId, dm.name, dm.avatar, back) ??
            DirectMessageScreen(userId: dm.userId, userName: dm.name, userAvatar: dm.avatar, onBack: back),
      ));
    }
    if (_showConversations) {
      void back() => setState(() => _showConversations = false);
      return _fill(parts.conversations?.call(context, back, _openDm) ?? ConversationListScreen(onBack: back, onOpenChat: _openDm));
    }
    final selectedUser = _selectedUserId;
    if (selectedUser != null) {
      final custom = parts.profile?.call(context, selectedUser, _profileBack);
      if (custom != null) return SliverToBoxAdapter(child: custom);
      return UserProfileScreen(
        key: ValueKey('profile-$selectedUser'),
        userId: selectedUser,
        onBack: _profileBack,
        onUserClick: _userClick,
        onSendMessage: _openDm,
        onEditProfile: widget.onEditProfile,
        onCreatePost: () => setState(() {
          _createReturnUserId = selectedUser;
          _selectedUserId = null;
          _selectedGroupId = null;
          _showCreatePost = true;
        }),
      );
    }
    if (_showCreatePost) {
      void back() => setState(() {
            _showCreatePost = false;
            _initialBlog = null;
            _selectedUserId = _createReturnUserId;
            _createReturnUserId = null;
          });
      return SliverToBoxAdapter(
        child: parts.composer?.call(context, back) ?? CreatePostScreen(onBack: back, groupId: _selectedGroupId, initialBlog: _initialBlog),
      );
    }
    final postId = _openPostId;
    if (postId != null) {
      void back() => setState(() {
            _openPostId = null;
            _openCommentId = null;
          });
      final custom = parts.post?.call(context, postId, _openCommentId, back);
      if (custom != null) return SliverToBoxAdapter(child: custom);
      return SinglePostView(key: ValueKey('post-$postId'), postId: postId, commentId: _openCommentId, onBack: back, onUserClick: _userClick);
    }
    final groupId = _selectedGroupId;
    if (groupId != null) return _fill(ref.watch(chatGroupScreenProvider)(context, groupId, () => setState(() => _selectedGroupId = null)));

    return KeyedSubtree(key: ValueKey('community-$_deepLinkKey'), child: _feed(context, parts));
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _searchDebounce?.cancel();
        _searchCtrl.clear();
        _search = '';
      } else if (_activeTab != 'feed') {
        _activeTab = 'feed';
      }
    });
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted && value.trim() != _search) setState(() => _search = value.trim());
    });
  }

  /// White search pill (height 52, radius 26, search icon soft, no border) of the v4 kit.
  Widget _searchField() {
    final style = V4.t(15, color: V4.ink, height: 1.3);
    return Container(
      key: const ValueKey('community-search'),
      height: 52,
      padding: const EdgeInsetsDirectional.only(start: 18, end: 6),
      decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(26), boxShadow: V4.cardShadow),
      child: Row(children: [
        const V4Svg('<circle cx="11" cy="11" r="7"/><path d="M21 21l-4.3-4.3"/>', size: 18, color: V4.soft, strokeWidth: 1.8),
        const SizedBox(width: 10),
        Expanded(
          child: Stack(alignment: AlignmentDirectional.centerStart, children: [
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _searchCtrl,
              builder: (context, v, _) => v.text.isEmpty
                  ? IgnorePointer(child: Text(tr('countryselect_axtar', 'Axtar...'), maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(color: V4.faint)))
                  : const SizedBox.shrink(),
            ),
            EditableText(
            controller: _searchCtrl,
            focusNode: _searchFocus,
            autofocus: true,
            style: style,
            cursorColor: V4.primary,
            backgroundCursorColor: V4.faint,
            textInputAction: TextInputAction.search,
            onChanged: _onSearchChanged,
            onSubmitted: (v) {
              _searchDebounce?.cancel();
              setState(() => _search = v.trim());
            },
          ),
          ]),
        ),
        V4RoundButton(
          size: 40,
          color: const V4Auto(0x00FFFFFF),
          semanticLabel: tr('common_bagla', 'Bağla'),
          onTap: _toggleSearch,
          child: const V4Svg('<path d="M18 6L6 18M6 6l12 12"/>', size: 16, color: V4.soft, strokeWidth: 1.8),
        ),
      ]),
    );
  }

  final FocusNode _searchFocus = FocusNode();

  Widget _feed(BuildContext context, CommunityScreenParts parts) {
    final user = ref.watch(authUserProvider);
    final profile = ref.watch(authProfileProvider);
    final own = profile != null && profile.userId == user?.id ? profile : null;
    final lifeStage = ref.watch(userStoreProvider.select((s) => s.lifeStage));
    final headerKey = 'community_header_${lifeStage ?? 'mommy'}';
    final dynamicHeader = ref.watch(appSettingProvider(headerKey));
    final headerText = dynamicHeader is String ? tr(headerKey, dynamicHeader) : chatTr('communityscreen_diger_analar_ile_elaqede_olun_4830a3', 'Digər analar ilə əlaqə olun');
    final notifications = ref.watch(communityNotificationsUnreadProvider);
    final dms = ref.watch(communityDmUnreadProvider);
    final banner = ref.watch(communityBannerProvider);
    final stories = ref.watch(communityStoriesBarProvider);

    // v4 header: eyebrow 13px soft, title 26px w600 (-0.02em), 46px white circle buttons (gap 10).
    Widget round({required String label, required Widget icon, required VoidCallback onTap, String? badge}) => SizedBox(
          width: 46,
          height: 46,
          child: Stack(clipBehavior: Clip.none, children: [
            V4RoundButton(onTap: onTap, semanticLabel: label, child: icon),
            if (badge != null) _V4CountBadge(badge),
          ]),
        );

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(20, 11, 20, 0),
      child: Row(children: [
        if (widget.onBack != null) ...[
          V4RoundButton(onTap: widget.onBack, child: const V4Svg('<path d="M15 18l-6-6 6-6"/>', size: 20, strokeWidth: 1.8)),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(headerText, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(13, color: V4.soft, height: 1.3)),
            const SizedBox(height: 2),
            Semantics(
              header: true,
              child: Text(chatTr('communityscreen_cemiyyet_2dc44d', 'Cəmiyyət'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(26, weight: FontWeight.w600, ls: -0.02, height: 1.25)),
            ),
          ]),
        ),
        // Artboard: search, notifications, messages. The own community profile moved to the "Mənim postlarım"
        // section (link above that feed).
        const SizedBox(width: 10),
        round(
          label: copyText('redesign', 'search'),
          icon: const V4Svg('<circle cx="11" cy="11" r="7"/><path d="M21 21l-4.3-4.3"/>', size: 20, strokeWidth: 1.8),
          onTap: _toggleSearch,
        ),
        if (widget.onOpenNotifications != null) ...[
          const SizedBox(width: 10),
          round(
            label: tr('notificationsscreen_bildirisler_54eb88', 'Bildirişlər'),
            icon: const V4Svg('<path d="M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"/><path d="M10.3 21a1.94 1.94 0 0 0 3.4 0"/>', size: 21, strokeWidth: 1.8),
            onTap: widget.onOpenNotifications!,
            badge: notifications > 0 ? (notifications > 99 ? '99+' : '$notifications') : null,
          ),
        ],
        const SizedBox(width: 10),
        round(
          label: chatTr('bottomnav_mesajlar', 'Mesajlar'),
          icon: const V4Svg('<path d="M7.9 20A9 9 0 1 0 4 16.1L2 22z"/>', size: 21, strokeWidth: 1.8),
          onTap: () => setState(() => _showConversations = true),
          badge: dms > 0 ? (dms > 9 ? '9+' : '$dms') : null,
        ),
      ]),
    );

    void pickFeed(CommunityFeedView view) {
      setState(() {
        _activeTab = 'feed';
        _feedView = view;
      });
    }

    // Filter chips (Qruplar included): height 44, radius 22, 14px w600; selected #D93A40.
    final chips = Semantics(
      container: true,
      label: tr('community_feed_filters', 'Paylaşım bölmələri'),
      child: V4ChipRow(children: [
        for (final (id, label, view) in <(String, String, CommunityFeedView?)>[
          ('recent', tr('postsearchfilter_en_son_473654', 'Ən son'), CommunityFeedView.recent),
          ('popular', tr('postsearchfilter_populyar', 'Populyar'), CommunityFeedView.popular),
          ('groups', chatTr('chat_groups', 'Qruplar'), null),
          ('mine', tr('community_my_posts', 'Mənim postlarım'), CommunityFeedView.mine),
          ('following', tr('community_following', 'İzlədiklərim'), CommunityFeedView.following),
          ('saved', tr('community_saved', 'Saxlanmışlar'), CommunityFeedView.saved),
        ])
          V4Chip(
            key: ValueKey('community-filter-$id'),
            label: label,
            selected: view == null ? _activeTab == 'groups' : (_activeTab == 'feed' && _feedView == view),
            onTap: () {
              if (view == null) {
                setState(() => _activeTab = 'groups');
              } else {
                pickFeed(view);
              }
              _scrollToTop();
            },
          ),
      ]),
    );

    void create() => setState(() => _showCreatePost = true);
    final feed = parts.feed?.call(context, onCreatePost: create, onUserClick: _userClick) ??
        CommunityPostFeed(
          key: ValueKey('feed-${_feedView.id}-$_search'),
          view: _feedView,
          search: _search,
          onUserClick: _userClick,
          onCreatePost: create,
          onExplore: () => setState(() => _feedView = CommunityFeedView.recent),
        );

    // The new-post FAB (`right 20, bottom 112`, fixed to the viewport above the floating nav).
    final fab = _CommunityFab(label: trInline('CommunityScreen.dart', 'Yeni post yaz'), onTap: create);

    return SliverPadding(
      // Bottom: clears the FAB (60px at 112px from the bottom) under the last card.
      padding: const EdgeInsets.only(bottom: 80),
      sliver: SliverMainAxisGroup(slivers: [
        SliverToBoxAdapter(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            fab,
            Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: banner(context, 'community_banner')),
            header,
            if (_searchOpen) Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 0), child: _searchField()),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: stories(context, groupId: null, autoOpenStoryId: _openStoryId, onAutoOpenConsumed: () => setState(() => _openStoryId = null)),
            ),
            const SizedBox(height: 18),
            chips,
          ]),
        ),
        if (_activeTab == 'groups')
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            sliver: SliverToBoxAdapter(
              child: ref.watch(communityGroupsPanelProvider)(context, search: '', onOpen: (id) => setState(() => _selectedGroupId = id)),
            ),
          )
        else ...[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            sliver: SliverToBoxAdapter(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                banner(context, 'community_top'),
                banner(context, 'community_inline'),
                if (user != null && _feedView == CommunityFeedView.mine)
                  Padding(padding: const EdgeInsets.only(top: 14), child: _OwnProfileLink(avatarUrl: own?.avatarUrl, onTap: () => _userClick(user.id))),
                const SizedBox(height: 14),
              ]),
            ),
          ),
          SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 20), sliver: feed),
        ],
      ]),
    );
  }
}

const String _userSvg = '<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/>';

/// "Cəmiyyət profilim" row above the own-posts feed (the header profile button of the old design): white list card
/// (radius 24, padding 12x14), 36px avatar, 14px w600 label, chevron.
class _OwnProfileLink extends StatelessWidget {
  const _OwnProfileLink({required this.avatarUrl, required this.onTap});
  final String? avatarUrl;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final label = tr('community_my_profile', 'Cəmiyyət profilim');
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('community-own-profile'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(color: V4.white, borderRadius: BorderRadius.circular(24), boxShadow: V4.cardShadow),
          child: Row(children: [
            (avatarUrl ?? '').isNotEmpty
                ? CommunityAvatar(size: 36, url: avatarUrl, fallbackColor: V4.coralTint, fallbackWidget: const V4Svg(_userSvg, size: 18, strokeWidth: 1.8))
                : Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(color: V4.coralTint, shape: BoxShape.circle),
                    child: const V4Svg(_userSvg, size: 18, color: V4.primaryText, strokeWidth: 1.8),
                  ),
            const SizedBox(width: 12),
            Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: V4.t(14, weight: FontWeight.w600, height: 1.3))),
            const AIcon(AIcons.chevronRight, size: 16, color: V4Auto(0xFFA99A9E), strokeWidth: 1.8, mirrorInRtl: true),
          ]),
        ),
      ),
    );
  }
}

/// Header count badge: `top -2, right -4, h 20, min-w 20, padding 0 5, radius 10, #D93A40, 10px w700 white`.
class _V4CountBadge extends StatelessWidget {
  const _V4CountBadge(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Positioned(
        top: -2,
        right: -4,
        child: IgnorePointer(
          child: Container(
            constraints: const BoxConstraints(minWidth: 20),
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            alignment: Alignment.center,
            decoration: BoxDecoration(color: V4.primary, borderRadius: BorderRadius.circular(10)),
            child: Text(text, style: V4.t(10, weight: FontWeight.w700, color: V4.onPrimary, height: 1)),
          ),
        ),
      );
}

/// The v4 new-post FAB, shown through an [OverlayPortal] so it stays fixed above the scrolling feed (the tab is a
/// sliver of the shell's scroll view). Without an [Overlay] ancestor nothing is shown.
class _CommunityFab extends StatefulWidget {
  const _CommunityFab({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;
  @override
  State<_CommunityFab> createState() => _CommunityFabState();
}

class _CommunityFabState extends State<_CommunityFab> {
  final OverlayPortalController _portal = OverlayPortalController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_portal.isShowing) _portal.show();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (Overlay.maybeOf(context) == null) return const SizedBox.shrink();
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: (context) => PositionedDirectional(
        end: 20,
        bottom: 112 + MediaQuery.paddingOf(context).bottom,
        child: V4Fab(key: const ValueKey('community-fab'), onTap: widget.onTap, semanticLabel: widget.label),
      ),
      child: const SizedBox.shrink(),
    );
  }
}

/// `text-transform: uppercase` of `.a-eyebrow`.
String cssUpperText(String text) => cssUpper(text);

class _BlockedScreen extends StatelessWidget {
  const _BlockedScreen({required this.block});
  final ActiveBlock block;

  @override
  Widget build(BuildContext context) {
    final a = context.a;
    final expires = block.expiresAt == null ? null : DateTime.tryParse(block.expiresAt!);
    String? expiry;
    if (expires != null) {
      try {
        expiry = formatIntlDateTemplate(normalizeAppLanguage(currentLanguage()), 'dmyhm', expires.toLocal());
      } catch (_) {
        expiry = expires.toLocal().toString();
      }
    }
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height * 0.8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: const V4Auto(0xFFFEF2F2), borderRadius: BorderRadius.circular(24)), // bg-red-50
            alignment: Alignment.center,
            child: const AIcon(AIcons.ban, size: 32, color: V4Auto(0xFFEF4444)), // text-red-500
          ),
          const SizedBox(height: 16),
          Text(tr('community_blocked_title', 'Community girişiniz bloklanıb'), textAlign: TextAlign.center, style: px(18, weight: FontWeight.w900, color: a.ink)),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 384),
            child: Text(
              tr('community_blocked_subtitle', 'Qaydaların pozulmasına görə community bölməsində paylaşım etmək imkanınız məhdudlaşdırılıb.'),
              textAlign: TextAlign.center,
              style: px(14, color: a.inkSoft),
            ),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 384),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: a.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: a.line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('blocked_reason_label', 'Bloklanma səbəbi').toUpperCase(), style: px(11, weight: FontWeight.w700, color: a.warnInk, ls: 0.025)),
                const SizedBox(height: 4),
                Text((block.reason ?? '').isNotEmpty ? block.reason! : tr('blocked_reason_default', 'Qaydaların pozulması'), style: px(14, color: a.ink)),
                const SizedBox(height: 8),
                Text(expiry != null ? '${tr('blocked_until', 'Blokun bitmə tarixi:')} $expiry' : tr('blocked_permanent', 'Bu blok daimidir.'),
                    style: px(12, color: a.inkSoft)),
              ]),
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(tr('blocked_appeal', 'Bunun səhv olduğunu düşünürsünüzsə, support@anacan.az ünvanına yazın.'),
                textAlign: TextAlign.center, style: px(11, color: a.inkFaint)),
          ),
        ]),
      ),
    );
  }
}

/// [CommunityScreen] in its own scroll view (previews, tests, a standalone page).
class CommunityScreenPage extends StatelessWidget {
  const CommunityScreenPage({super.key, required this.screen});
  final CommunityScreen screen;
  @override
  Widget build(BuildContext context) => CommunityToastListener(child: CommunityScope(child: CustomScrollView(slivers: [screen])));
}
