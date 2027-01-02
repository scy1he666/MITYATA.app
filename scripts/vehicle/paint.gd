extends RefCounted
## Factory body colours of the VAZ 2107 (code, name, approximate hex).
## Hex values come from published VAZ paint tables and are only approximate:
## the game lighting and clearcoat change the final look.
## Index ORIGINAL (-1) keeps the colour the model came with.

const ORIGINAL := -1
const LIST := [
	["233", "Белый", "#C2C1BD"],
	["202", "Снежно-белый", "#C5C5D0"],
	["240", "Белое облако", "#CFCFCF"],
	["691", "Платина", "#7D787F"],
	["110", "Рубин", "#991010"],
	["127", "Вишня", "#59070F"],
	["165", "Коррида", "#A8230D"],
	["222", "Жёлтый", "#D9B63E"],
	["425", "Голубая адриатика", "#2B76B5"],
	["427", "Серо-голубой", "#6294B7"],
	["464", "Валентина", "#405685"],
	["441", "Индиго", "#0F123A"],
	["438/471", "Тёмно-синий", "#0C121E"],
	["325", "Липа зелёная", "#669761"],
	["373", "Дармина", "#4C8477"],
	["360", "Сочи", "#1F2B27"],
	["H04", "Чёрный жемчуг", "#0B0C0C"],
]


static func count() -> int:
	return LIST.size()


## Transparent colour means "keep the model's own paint" (see imported_model.gd).
static func color(index: int) -> Color:
	if index < 0 or index >= LIST.size():
		return Color(0.0, 0.0, 0.0, 0.0)
	return Color(LIST[index][2])


static func swatch(index: int) -> Color:
	if index < 0 or index >= LIST.size():
		return Color(0.42, 0.46, 0.52, 1.0)
	return Color(LIST[index][2])


static func label(index: int) -> String:
	if index < 0 or index >= LIST.size():
		return "заводской"
	return LIST[index][1]
