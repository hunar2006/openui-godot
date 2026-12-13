@tool
class_name OpenUIRemoteImage
extends PanelContainer
## Shows an image from an http(s) URL. Downloads with HTTPRequest, caches the
## texture per URL and shows the alt text while loading or when the image
## cannot be shown. Other URL schemes are never fetched.

## Set to false to never touch the network (tests, offline builds).
static var allow_network := true
## Optional hook to supply textures yourself: func(url: String) -> Texture2D.
static var texture_provider: Callable

static var _cache: Dictionary = {}

@export var url := "":
	set(v):
		if v == url:
			return
		url = v
		if is_node_ready():
			_load()
@export var alt := "":
	set(v):
		alt = v
		if _label != null:
			_label.text = alt if alt != "" else "Image"
## How the texture fills the box.
@export var stretch_mode := TextureRect.STRETCH_KEEP_ASPECT_COVERED

var _texture_rect: TextureRect
var _label: Label
var _request: HTTPRequest


func _init() -> void:
	theme_type_variation = &"OpenUICardSunk"
	mouse_filter = Control.MOUSE_FILTER_PASS
	clip_contents = true
	_texture_rect = TextureRect.new()
	_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_texture_rect)
	_label = Label.new()
	_label.theme_type_variation = &"OpenUIMuted"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.text = "Image"
	add_child(_label)


func _ready() -> void:
	_texture_rect.stretch_mode = stretch_mode
	_load()


func _load() -> void:
	_texture_rect.texture = null
	_label.visible = true
	var u := url.strip_edges()
	if u == "":
		return
	if texture_provider.is_valid():
		var provided: Variant = texture_provider.call(u)
		if provided is Texture2D:
			_show(provided)
			return
	if _cache.has(u):
		_show(_cache[u])
		return
	if not allow_network or not OpenUIRenderer.is_safe_url(u):
		return
	if _request == null:
		_request = HTTPRequest.new()
		_request.timeout = 15.0
		_request.request_completed.connect(_on_completed)
		add_child(_request)
	else:
		_request.cancel_request()
	_request.set_meta(&"url", u)
	_request.request(u)


func _on_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var u: String = _request.get_meta(&"url", "")
	if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
		return
	var tex := decode(body)
	if tex == null:
		return
	_cache[u] = tex
	if u == url.strip_edges():
		_show(tex)


func _show(tex: Texture2D) -> void:
	_texture_rect.texture = tex
	_label.visible = false


## Decodes PNG, JPEG, WebP, BMP or SVG bytes into a texture.
static func decode(body: PackedByteArray) -> Texture2D:
	if body.size() < 4:
		return null
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	if body[0] == 0x89 and body[1] == 0x50:
		err = img.load_png_from_buffer(body)
	elif body[0] == 0xFF and body[1] == 0xD8:
		err = img.load_jpg_from_buffer(body)
	elif body.size() > 12 and body.slice(8, 12).get_string_from_ascii() == "WEBP":
		err = img.load_webp_from_buffer(body)
	elif body[0] == 0x42 and body[1] == 0x4D:
		err = img.load_bmp_from_buffer(body)
	else:
		var head := body.slice(0, mini(body.size(), 512)).get_string_from_utf8()
		if head.contains("<svg"):
			err = img.load_svg_from_buffer(body)
	if err != OK:
		return null
	return ImageTexture.create_from_image(img)
