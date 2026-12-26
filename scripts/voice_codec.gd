extends RefCounted
## Сжатие голоса: Opus из плагина TwoVoip, 48 кГц, около 32 кбит/с на человека.
## Пакет: [громкость u8][метки u8][Opus]. В каждом лежит и копия прошлого, на случай потери.

const RATE := 48000
const FRAME := 960            # 20 мс
const FRAME_TIME := 0.02
const HEADER := 2
const MAX_PACKET := 600
const BITRATE := 32000
const START := 1              # метки: первое и последнее в реплике
const END := 2


static func available() -> bool:
	return ClassDB.class_exists("TwoVoipOpusEncoder")


## У каждой непрерывной речи свой кодировщик: Opus помнит прошлое.
static func make_encoder() -> RefCounted:
	if not available():
		return null
	var e: RefCounted = ClassDB.instantiate("TwoVoipOpusEncoder")
	e.initialize(RATE, 1, FRAME)
	e.set_bitrate(BITRATE)
	e.set_complexity(8)
	e.set_signal_type(1)      # речь
	e.set_inband_perc(15)     # запас на потери
	return e


static func encode(encoder: RefCounted, frames: PackedVector2Array, loudness: float, flags := 0) -> PackedByteArray:
	if not encoder:
		return PackedByteArray()
	return encoder.encode_chunk(frames, PackedByteArray([int(clampf(loudness, 0.0, 1.0) * 255.0), flags]))


static func is_valid(data: PackedByteArray) -> bool:
	return data.size() > HEADER and data.size() <= MAX_PACKET


static func loudness_of(data: PackedByteArray) -> float:
	return data[0] / 255.0


static func flags_of(data: PackedByteArray) -> int:
	return data[1]


## Есть ли внутри копия прошлого кусочка. Opus кладёт её только в речь.
static func has_copy(data: PackedByteArray) -> bool:
	var toc := data[HEADER]
	return data.size() > HEADER + 1 and toc >> 3 < 16 and toc & 3 == 0 and data[HEADER + 1] >> 6 & 1 == 1


## Готовая реплика из ровного звука: для проверок.
static func test_phrase(count: int, loudness := 0.5) -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	var encoder := make_encoder()
	for n in count:
		var frames := PackedVector2Array()
		frames.resize(FRAME)
		for i in FRAME:
			var s := sin(TAU * 220.0 * (n * FRAME + i) / RATE) * 0.12
			frames[i] = Vector2(s, s)
		out.append(encode(encoder, frames, loudness, START if n == 0 else 0))
	return out
