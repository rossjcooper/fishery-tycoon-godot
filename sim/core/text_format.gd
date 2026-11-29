class_name TextFormat
extends RefCounted
## Formatting for money, weights and fish names, shared by the sim's messages
## and (later) the UI. Ported from money(), fmtLb(), fishName0() and kindName().


## £1,234 or −£56, rounded to the pound.
static func money(amount: float) -> String:
	var prefix := "−£" if amount < 0.0 else "£"
	return prefix + group_thousands(int(absf(JsCompat.round_half_up(amount))))


## £12.50 when there are pence, otherwise the same as money().
static func money_with_pence(amount: float) -> String:
	if fmod(amount, 1.0) != 0.0:
		return "£" + JsCompat.to_fixed(amount, 2)
	return money(amount)


## 1234567 -> "1,234,567"
static func group_thousands(whole_number: int) -> String:
	var digits := str(absi(whole_number))
	var grouped := ""
	while digits.length() > 3:
		grouped = "," + digits.right(3) + grouped
		digits = digits.left(digits.length() - 3)
	return ("-" if whole_number < 0 else "") + digits + grouped


## Pounds and ounces: 12lb 4oz, or 9oz under a pound.
static func weight(pounds: float) -> String:
	var whole_pounds := floori(pounds)
	var ounces := JsCompat.round_to_int((pounds - whole_pounds) * 16.0)
	if ounces == 16:
		whole_pounds += 1
		ounces = 0
	if whole_pounds > 0:
		return "%dlb %doz" % [whole_pounds, ounces]
	return "%doz" % ounces


## The fish's name, or "Mirror no. 12" / "Pike no. 40" if it hasn't got one.
static func fish_name(fish: Fish) -> String:
	if fish.name != "":
		return fish.name
	if fish.species == "carp":
		return "%s no. %d" % [GameDefs.CARP_VARIETIES[fish.variety].name, fish.id]
	return "%s no. %d" % [GameDefs.SPECIES[fish.species].name, fish.id]


## "mirror carp", "pike" and so on, for sentences.
static func kind_name(fish: Fish) -> String:
	if fish.species == "carp":
		return GameDefs.CARP_VARIETIES[fish.variety].name.to_lower() + " carp"
	return GameDefs.SPECIES[fish.species].name.to_lower()
