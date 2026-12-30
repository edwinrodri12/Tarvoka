extends RefCounted

# A short full arrangement can be authentic. Check the actual imported master
# against the manifest instead of assuming a minimum song length.
static func matches(stream: AudioStream, id: String) -> bool:
    if not stream is AudioStreamOggVorbis:
        return false
    var manifest: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://assets/audio/music/soundtrack_manifest.json"))
    if not manifest is Dictionary:
        return false
    for row: Dictionary in manifest.get("tracks", []):
        if row.get("id") == id:
            return (row["resource"] == stream.resource_path
                and float(row["seconds"]) > 5.0
                and absf(stream.get_length() - float(row["seconds"])) < 0.12
                and stream.loop == bool(row["loop"]))
    return false
