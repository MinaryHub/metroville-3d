class_name Josa
extends RefCounted

# The Korean particle that fits the word before it: pick("은하항시", "을/를") -> "를", on("왕궁", "이/가") -> "왕궁이"

static func on(word: String, pair: String) -> String:
	return word + pick(word, pair)

# pair: "with a final consonant/without one", as in "을/를", "은/는", "이/가", "과/와", "으로/로"
static func pick(word: String, pair: String) -> String:
	var tail := _final(word)
	if tail == 8 and pair.begins_with("으로"):
		tail = 0          # (서울로, 7로)
	return pair.get_slice("/", 0 if tail > 0 else 1)

# Number of the final consonant of the last letter or figure that is read aloud (0: none, 8: ㄹ)
static func _final(word: String) -> int:
	for i in range(word.length() - 1, -1, -1):
		var c := word.unicode_at(i)
		if c >= 0xAC00 and c <= 0xD7A3:
			return (c - 0xAC00) % 28
		if c >= 48 and c <= 57:
			return [21, 8, 0, 16, 0, 0, 1, 8, 8, 0][c - 48]
		if (c >= 65 and c <= 90) or (c >= 97 and c <= 122):
			return {"L": 8, "M": 16, "N": 4, "R": 8}.get(char(c).to_upper(), 0)
	return 0
