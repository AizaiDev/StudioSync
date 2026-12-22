--!strict

const FILE_HEADER_BYTES = 32
const CHUNK_HEADER_BYTES = 16
const LZ4_MIN_MATCH = 4
const LZ4_LONG_LENGTH = 15
const LZ4_FULL_BYTE = 255
const PACK_PROPERTY = "TexturePackContent"
const MATERIAL_CLASS = "MaterialVariant"

const TexturePack = {}

local function DecodeLz4(source: buffer, start: number, compressedSize: number, size: number): buffer
	const decoded = buffer.create(size)
	const sourceEnd = start + compressedSize
	local readAt = start
	local writeAt = 0

	local function ReadLength(nibble: number): number
		local length = nibble
		if nibble == LZ4_LONG_LENGTH then
			local extra = LZ4_FULL_BYTE
			while extra == LZ4_FULL_BYTE do
				extra = buffer.readu8(source, readAt)
				readAt += 1
				length += extra
			end
		end
		return length
	end

	while readAt < sourceEnd do
		const token = buffer.readu8(source, readAt)
		readAt += 1
		const literalLength = ReadLength(bit32.rshift(token, 4))
		buffer.copy(decoded, writeAt, source, readAt, literalLength)
		readAt += literalLength
		writeAt += literalLength
		if readAt >= sourceEnd then
			break
		end
		const matchAt = writeAt - buffer.readu16(source, readAt)
		readAt += 2
		const matchLength = ReadLength(bit32.band(token, LZ4_LONG_LENGTH)) + LZ4_MIN_MATCH
		for offset = 0, matchLength - 1 do
			buffer.writeu8(decoded, writeAt + offset, buffer.readu8(decoded, matchAt + offset))
		end
		writeAt += matchLength
	end
	assert(writeAt == size, `LZ4 chunk decoded to {writeAt} of {size} bytes`)
	return decoded
end

--- Reads a SerializeInstancesAsync file that holds one MaterialVariant, whatever its children, and says
--- whether the variant's hidden TexturePackContent names a texture pack. Errors when the file has no
--- such property.
function TexturePack.IsLinked(file: buffer): boolean
	local materialClassId: number? = nil
	local chunkAt = FILE_HEADER_BYTES
	while chunkAt < buffer.len(file) do
		const chunkName = buffer.readstring(file, chunkAt, 4)
		const compressedSize = buffer.readu32(file, chunkAt + 4)
		const size = buffer.readu32(file, chunkAt + 8)
		const dataAt = chunkAt + CHUNK_HEADER_BYTES
		if chunkName == "INST" or chunkName == "PROP" then
			const compressed = compressedSize > 0
			const chunk = if compressed then DecodeLz4(file, dataAt, compressedSize, size) else file
			const base = if compressed then 0 else dataAt
			const classId = buffer.readu32(chunk, base)
			const nameLength = buffer.readu32(chunk, base + 4)
			const name = buffer.readstring(chunk, base + 8, nameLength)
			if chunkName == "INST" and name == MATERIAL_CLASS then
				materialClassId = classId
			elseif chunkName == "PROP" and name == PACK_PROPERTY and classId == materialClassId then
				const sourceTypeAt = base + 9 + nameLength
				return buffer.readu32(chunk, sourceTypeAt) ~= 0
			end
		end
		chunkAt = dataAt + (if compressedSize > 0 then compressedSize else size)
	end
	error(`Roblox's file format has no {PACK_PROPERTY} where this expects it`, 0)
end

return TexturePack
