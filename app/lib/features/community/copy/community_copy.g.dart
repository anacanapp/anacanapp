// GENERATED - do not edit; run node app/lib/features/community/copy/gen_community_copy.mjs
// Ported from: scripts/i18n/community-moderation-copy.json, scripts/i18n/feature37-copy.json (blog_* keys),
//              date-fns 3.6 locales (formatDistance with addSuffix, formatDistanceStrict tokens)
// The text of every language is in assets/i18n/<lang>.json under @copy.<section>.* (core/i18n/copy_tables.dart).

import '../../../core/i18n/copy_tables.dart';

/// `moderationText` (scripts/i18n/community-moderation-copy.json, every language).
const CopyTable kCommunityModerationCopy = CopyTable('community.moderation');

/// `feature37Text` blog_* keys (shared blog cards / attachment picker).
const CopyTable kCommunityFeature37Copy = CopyTable('community.blog');

/// date-fns `formatDistance(token, count, { addSuffix: true, comparison })` per app language: token → [past strings,
/// future strings] for count 1..N (index = count - 1).
const CopyPack kSuffixDistance = CopyPack('community.distance.suffix');

/// date-fns `formatDistance(token, count)` (no suffix) for the formatDistanceStrict tokens: token → strings for
/// count 0..N (index = count).
const CopyPack kStrictDistance = CopyPack('community.distance.strict');
