extends RefCounted

# The ten characters one phone shows and the other types: the address inside
# the shared Wi-Fi, which of the reserved ports is open and a secret, so
# nobody else on that network walks into the match.
const ALPHABET := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
const PORTS := [47810,47811,47812,47813]
const SECRETS := 65536
const LENGTH := 10

static func write(address: String, port: int, secret: int) -> String:
	var parts := address.split(".")
	var index := PORTS.find(port)
	if parts.size() != 4 or index < 0 or secret < 0 or secret >= SECRETS:
		return ""
	var number := 0
	for part in parts:
		if not part.is_valid_int() or int(part) < 0 or int(part) > 255:
			return ""
		number = number*256+int(part)
	number = (number*4+index)*SECRETS+secret
	var text := ""
	for i in range(LENGTH):
		text = ALPHABET[number%32]+text
		number >>= 5
	return text.left(5)+"-"+text.right(5)

# Forgiving with lower case, spaces and the letters people confuse.
static func read(text: String) -> Dictionary:
	var clean := text.to_upper().replace(" ","").replace("-","").replace("O","0").replace("I","1").replace("L","1")
	if clean.length() != LENGTH:
		return {}
	var number := 0
	for letter in clean:
		var value := ALPHABET.find(letter)
		if value < 0:
			return {}
		number = number*32+value
	var secret := number%SECRETS
	number = number >> 16
	var port: int = PORTS[number%4]
	number = number >> 2
	var parts: Array[String] = []
	for i in range(4):
		parts.push_front(str(number%256))
		number = number >> 8
	return {"address":".".join(parts),"port":port,"secret":secret}

# The phone may have mobile data, Wi-Fi and its own hotspot at once: the
# address that the other phone can reach comes first.
static func addresses() -> Array[String]:
	var ranked: Array = []
	for card in IP.get_local_interfaces():
		var name := (str(card.get("name",""))+" "+str(card.get("friendly",""))).to_lower()
		for address in card.get("addresses",[]):
			var rank := _rank(name,str(address))
			if rank < 9:
				ranked.append([rank,str(address)])
	ranked.sort_custom(func(a,b): return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1]))
	var result: Array[String] = []
	for entry in ranked:
		if not result.has(entry[1]):
			result.append(entry[1])
	return result

static func _rank(name: String, address: String) -> int:
	if not address.is_valid_ip_address() or address.contains(":"):
		return 9
	for mobile in ["rmnet","ccmni","pdp","tun","dummy","docker","vethernet","virtual"]:
		if name.contains(mobile):
			return 9
	var private := address.begins_with("192.168.") or address.begins_with("10.")
	if address.begins_with("172."):
		var second := int(address.split(".")[1])
		private = second >= 16 and second <= 31
	if not private:
		return 9
	for near in ["wlan","wi-fi","wifi","ap0","swlan","wlp"]:
		if name.contains(near):
			return 0
	return 1 if address.begins_with("192.168.") else 2