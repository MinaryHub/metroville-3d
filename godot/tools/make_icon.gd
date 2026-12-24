extends SceneTree
# icon.svg -> the icon of the Windows program and its installer, every size drawn on its own instead of being stretched:
#   godot --headless --path godot -s res://tools/make_icon.gd -- <file.ico>
# The release build calls it (.github/workflows/build-windows-godot.yml); the file itself is not kept in the repository.

const SIZES := [16, 32, 48, 64, 128, 256]      # (the ones Godot puts into an .exe)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("usage: -- <file.ico>")
		quit(1)
		return
	var ico := make(FileAccess.get_file_as_string("res://icon.svg"))
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	if ico.is_empty() or f == null:
		push_error("no icon written to " + args[0])
		quit(1)
		return
	f.store_buffer(ico)
	f.close()
	print("ICON %s, %d sizes, %d bytes" % [args[0], SIZES.size(), ico.size()])
	quit(0)

static func make(svg: String) -> PackedByteArray:
	var whole := Image.new()
	if whole.load_svg_from_string(svg) != OK or whole.get_width() <= 0:
		return PackedByteArray()
	var pics: Array[PackedByteArray] = []
	for s: int in SIZES:
		var img := Image.new()
		if img.load_svg_from_string(svg, float(s) / whole.get_width()) != OK or img.get_size() != Vector2i(s, s):
			return PackedByteArray()
		pics.append(img.save_png_to_buffer())
	var out := StreamPeerBuffer.new()
	for v in [0, 1, SIZES.size()]:             # reserved, "icon", how many
		out.put_u16(v)
	var at := 6 + 16 * SIZES.size()
	for i in range(SIZES.size()):
		for v in [SIZES[i] % 256, SIZES[i] % 256, 0, 0]:      # width, height (0: 256), palette, reserved
			out.put_u8(v)
		out.put_u16(1)                         # planes, bits per pixel
		out.put_u16(32)
		out.put_u32(pics[i].size())
		out.put_u32(at)
		at += pics[i].size()
	for p in pics:
		out.put_data(p)
	return out.data_array
