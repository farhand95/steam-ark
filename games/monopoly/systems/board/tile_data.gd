class_name MonopolyTileData
extends Resource

enum TileType {
	GO,
	PROPERTY,
	CHANCE,
	COMMUNITY_CHEST,
	TAX,
	JAIL,
	FREE_PARKING,
	GO_TO_JAIL,
}

@export var tile_name: String = "Tile"
@export var tile_type: TileType = TileType.PROPERTY
@export var price: int = 100
@export var base_rent: int = 10
@export var dialogue_title: String = ""
