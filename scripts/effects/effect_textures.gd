class_name EffectTextures
extends RefCounted


static func rgb(size: int, data: PackedByteArray) -> ImageTexture:
	var image: Image = Image.create_from_data(size, size, false, Image.FORMAT_RGB8, data)

	image.generate_mipmaps()

	return ImageTexture.create_from_image(image)


static func packed(
		size: int,
		red: PackedByteArray,
		green: PackedByteArray,
		blue: PackedByteArray,
) -> ImageTexture:
	var data := PackedByteArray()
	data.resize(size * size * 3)

	for i in range(size * size):
		data[i * 3] = red[i]
		data[i * 3 + 1] = green[i]
		data[i * 3 + 2] = blue[i]

	return rgb(size, data)
