/// App-wide limits. The database checks and SQL functions use the same
/// numbers, so change them in both places (RLS_Policies.txt: section 1t for
/// the item checks, save_item_edit() and create_post()).
const int kMaxPhotosPerItem = 5;
const int kMaxItemsPerPost = 5;

/// Wanted entries per post. Each entry is a single item or a bundle.
const int kMaxWantsPerPost = 5;

/// Items inside one wanted bundle.
const int kMaxItemsPerWantBundle = 5;

/// Longest wanted item name, in characters.
const int kMaxWantLength = 60;

/// Longest item title, in characters. It is also stored as the model name,
/// and wants are matched to items by name. Matches items_title_length_chk.
const int kMaxItemTitleLength = 60;

/// Longest item description, in characters. Matches
/// items_description_length_chk.
const int kMaxItemDescriptionLength = 500;

/// Most people in one trade cycle. The database matcher uses the same number.
const int kMaxCycleLength = 5;