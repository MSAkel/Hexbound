class_name StationMenuBreakdownRow
extends HBoxContainer

## One source of extra Flavour and Mult on the Station menu: name, a dotted leader, then the amounts.

@onready var _source: Label = %Source
@onready var _amount: RichTextLabel = %Amount


## row is one entry of StationManager.get_bonus_breakdown. Call once the node is in the tree.
func setup(row: Dictionary) -> void:
	_source.text = str(row.get("source", ""))
	var parts: PackedStringArray = []
	var flavour := int(row.get("flavour", 0))
	if flavour != 0:
		parts.append("%+d {flavour}" % flavour)
	var mult := float(row.get("mult", 0.0))
	if not is_zero_approx(mult):
		parts.append("%s {mult}" % CountingNumber.format_additive_mult(mult))
	var scaled := int(row.get("scaled", 0))
	if scaled > 0:
		var card_word := "card" if scaled == 1 else "cards"
		parts.append("x%.2f on %d %s" % [float(row.get("scale", 1.0)), scaled, card_word])
	_amount.text = "[right]%s[/right]" % CardKeywordGlossary.to_bbcode("  ".join(parts))
