class_name CheckpointPickerPreview
extends MainMenu


func _ready() -> void:
	checkpoint_store.file_prefix = "user://qa_checkpoint_picker_preview"
	DungeonCheckpoint.default_file_prefix = checkpoint_store.file_prefix
	Game.create_character("Exploradora de prueba", 5, 1)
	checkpoint_store.write_slot(0, DungeonCheckpoint.capture(2, 1))
	checkpoint_store.write_slot(2, DungeonCheckpoint.capture(3, 1))
	super._ready()
