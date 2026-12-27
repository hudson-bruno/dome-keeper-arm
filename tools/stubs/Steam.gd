class_name Steam extends RefCounted
## Type-only stand-in. Engine.has_singleton("Steam") stays false, so Steam code paths are not taken.
const OVERLAY_TO_STORE_FLAG_NONE := 0
static func setItemPreview(_handle, _path) -> bool: return false
