extends RefCounted

const CACHE := "res://virus-payload.bin"
const DISK_SIZE:=901120
const QTX:="26f8ac655577b79beecf46fd772dacacc3c1bd9734db6c8ed6be084c7f3a29a1"
const SHOCK:="9ef85916aeee33d9f5e4127bee51caec07d8ac0bfbfd0771ff476bfddc6631be"
const EXE := "5b59ce1167986250c130a17473c925d1c557fbd48c4fb0b263239fdb29be5d79"
const IMAGE := "e07760522ed227b021969567094113bb5ac0e489e131786b25fa2afd54767cc4"
var packed:PackedByteArray
var cursor:int
var word:int

static func valid()->bool:
	return FileAccess.file_exists(CACHE) and FileAccess.get_sha256(CACHE)==IMAGE

static func digest(data:PackedByteArray)->String:
	var hash:=HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	return hash.finish().hex_encode()

# Read Amiga OFS data blocks, independent of the menu and filename.
func game_image(disk:PackedByteArray)->PackedByteArray:
	var reader:=StreamPeerBuffer.new()
	reader.data_array=disk
	reader.big_endian=true
	for block in range(2,1760):
		reader.seek(block*512)
		if reader.get_u32()!=8 or reader.get_u32()>=1760 or reader.get_u32()!=1: continue
		var data:=PackedByteArray()
		var sector:=block
		var sequence:=1
		while sector>=2 and sector<1760 and data.size()<102684:
			reader.seek(sector*512)
			if reader.get_u32()!=8: break
			reader.get_u32()
			if reader.get_u32()!=sequence: break
			var length:=reader.get_u32()
			if length<1 or length>488: break
			var start:=sector*512+24
			sector=reader.get_u32()
			data.append_array(disk.slice(start,start+length))
			sequence+=1
		if sector!=0: continue
		if data.size()==95532 and digest(data)==EXE: return unpack(data)
		if data.size()==102684 and digest(data)==QTX: return unpack_qtx(data)
	return shockwave(disk)

# The Shockwave/Axxess disk stores the entry jump and game separately.
# Only reset the known snapshot's display pointers, scratch and counters.
func shockwave(disk:PackedByteArray)->PackedByteArray:
	var image:=disk.slice(0x3124,0x312a)
	image.resize(0x3b200)
	image.append_array(disk.slice(0x3de00,0x6a400))
	if digest(image)!=SHOCK: return PackedByteArray()
	for base in [0x3ca20,0x3ca44]:
		for i in 8: image.encode_u16(base-0x1000+4*i,0)
	for i in range(0x4b4e0,0x4b546): image[i-0x1000]=0
	image.encode_u32(0x606a6-0x1000,0)
	image[0x606b1-0x1000]=4
	image.encode_u16(0x606b4-0x1000,0)
	image.encode_u32(0x609f4-0x1000,0)
	return image

# Quartex uses a second backwards compression format. The only difference
# within the port's memory range is the 19-byte credit on the title screen.
func unpack_qtx(exe:PackedByteArray)->PackedByteArray:
	start_bits(exe.slice(0x1c0,0x1c0+0x18f14))
	var image:=PackedByteArray()
	var pos:=0x6f000
	image.resize(pos)
	while pos>0:
		var length:=0
		var offset:=0
		if bits(1)==0:
			if bits(1):
				length=2
				offset=bits(8)
			else: length=bits(3)+1
		else:
			var code:=bits(2)
			if code==3: length=bits(8)+9
			elif code==2:
				length=bits(8)+1
				offset=bits(12)
			else:
				length=code+3
				offset=bits(9+code)
		for i in length:
			pos-=1
			image[pos]=image[pos+offset] if offset else bits(8)
	image.resize(0x67800)
	var credit:="(C) D.J.Braben 1988".to_ascii_buffer()
	for i in credit.size(): image[0x65e85-0x1000+i]=credit[i]
	return image

# Only decode a byte-for-byte known executable. Never execute disk code.
func bits(count:int)->int:
	var result:=0
	for i in count:
		if word<=1:
			cursor-=4
			word=packed.decode_u32(cursor)|0x100000000
		result=(result<<1)|(word&1)
		word>>=1
	return result

func start_bits(data:PackedByteArray):
	packed=data
	for i in range(0,packed.size(),4):
		packed.encode_u32(i,packed[i]<<24|packed[i+1]<<16|packed[i+2]<<8|packed[i+3])
	cursor=packed.size()-4
	word=packed.decode_u32(cursor)

func unpack(exe:PackedByteArray)->PackedByteArray:
	start_bits(exe.slice(32+0x50e,32+0x17506-8))
	var stream:=PackedByteArray()
	var pos:=0x2842b
	stream.resize(pos)
	while pos>0:
		var literals:=bits(3)
		if literals==7:
			literals=bits(10) if bits(1) else 7+bits(4)
			if literals==0: literals=bits(18)
		for i in literals:
			pos-=1
			stream[pos]=bits(8)
		if pos==0: break
		var length:=2+bits(2)
		if length==5:
			length+=bits(2)
			if length==7: length+=bits(2)
			elif length==8: length=bits(8)
		var width:=8
		if length==3:
			if not bits(1): width=14
		elif length>=4:
			width=16
			if bits(1): width=8 if bits(1) else 12
		var offset:=bits(width)
		for i in length:
			pos-=1
			stream[pos]=stream[pos+offset]
	var output:=PackedByteArray()
	var index:=0
	while index<stream.size():
		var value:=stream[index]
		index+=1
		if value==0xb2:
			var count:=stream[index]
			index+=1
			if count==1: break
			if count>0:
				value=stream[index]
				index+=1
				for i in count: output.append(value)
				continue
		output.append(value)
	return output

# Read one standard ADF in memory, never extract archive paths. Check the
# central directory before asking ZIPReader to allocate the output buffer.
func zipped_disk(path:String,file:FileAccess)->PackedByteArray:
	var empty:=PackedByteArray()
	var size:=file.get_length()
	if size<98 or size>2*DISK_SIZE: return empty
	file.seek(size-22)
	var end:=file.get_buffer(22)
	if end.decode_u32(0)!=0x06054b50 or end.decode_u16(10)!=1 or end.decode_u16(20)!=0: return empty
	var start:=end.decode_u32(16)
	if start+46>size-22 or start+end.decode_u32(12)!=size-22: return empty
	file.seek(start)
	var entry:=file.get_buffer(46)
	if entry.decode_u32(0)!=0x02014b50 or entry.decode_u32(24)!=DISK_SIZE: return empty
	var archive:=ZIPReader.new()
	if archive.open(path)!=OK: return empty
	var names:=archive.get_files()
	if names.size()!=1 or names[0].get_extension().to_lower()!="adf": return empty
	return archive.read_file(names[0])

func install(path:String)->String:
	var file:=FileAccess.open(path,FileAccess.READ)
	if not file: return "Could not open this file. Check read access."
	var disk:=PackedByteArray()
	if path.get_extension().to_lower()=="zip":
		disk=zipped_disk(path,file)
		if disk.size()!=DISK_SIZE: return "Choose a single-ADF ZIP or extract its ADF first."
	elif file.get_length()==DISK_SIZE:
		disk=file.get_buffer(DISK_SIZE)
	if disk.size()!=DISK_SIZE: return "Choose an 880 KiB ADF or a ZIP containing one ADF."
	var image:=game_image(disk)
	if image.is_empty(): return "Unknown version. Try QTX, Defjam/CCS or Shockwave/Axxess."
	if digest(image)!=IMAGE: return "Game data failed verification. Try another disk."
	var temp:=CACHE+".tmp"
	var out:=FileAccess.open(temp,FileAccess.WRITE)
	if not out: return "Extract the game to a writable folder first."
	out.store_buffer(image)
	out.close()
	if FileAccess.get_sha256(temp)!=IMAGE or DirAccess.rename_absolute(temp,CACHE)!=OK:
		DirAccess.remove_absolute(temp)
		return "Could not save game data. Check space and permissions."
	return ""
