extends SceneTree

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://.tools"))
	var fh := FileAccess.open("res://.tools/Notices.txt", FileAccess.WRITE)
	if fh == null:
		push_error("Cannot write .tools/Notices.txt")
		quit(1)
		return
	fh.store_line("LADA 2107 by tiunov.se (https://sketchfab.com/tiunov.se)")
	fh.store_line("https://sketchfab.com/3d-models/lada-2107-31201f80892b404a8e49c272490a664c")
	fh.store_line("CC BY 4.0 https://creativecommons.org/licenses/by/4.0/")
	fh.store_line("Adapted in Godot with chassis alignment, wheel animation and brake lights.")
	fh.store_line("LADA 2106 by ivsxworx (https://sketchfab.com/ivsxworx)")
	fh.store_line("https://sketchfab.com/3d-models/lada-2106-644ffb3c222241ca9ee1a1047deffb14")
	fh.store_line("CC BY 4.0 https://creativecommons.org/licenses/by/4.0/")
	fh.store_line("Engine sounds(2) by pauliuw (https://opengameart.org/content/engine-sounds2), CC0 1.0 public domain, used for LADA 2106 engine loop.")
	fh.store_line("LADA 2107 engine recording, provided by the project author (assets/audio/lada_2107_source_engine.wav), used for LADA 2107 engine loop. Rights to be confirmed before distribution.\n")
	fh.store_line("TOYOTA MARK II JZX81 model, source file from vecarz.com (assets/models/toyota_mark2.glb). Author and licence not confirmed in the file metadata; rights to be confirmed before distribution.")
	fh.store_line("Winter Drift textures and panorama from Poly Haven, CC0 1.0 (https://polyhaven.com/license)")
	fh.store_line("Snow Field 2: https://polyhaven.com/a/snow_field_2")
	fh.store_line("Snow 01: https://polyhaven.com/a/snow_01")
	fh.store_line("Asphalt Snow: https://polyhaven.com/a/asphalt_snow")
	fh.store_line("Engine audio for MITYATA S1 and Toyota Mark II, and additional LADA 2106 valve detail created with Sound and mixed with custom engine layers for this game.")
	fh.store_line(Engine.get_license_text())
	for item in Engine.get_copyright_info():
		fh.store_line("\n" + str(item.name))
		for part in item.parts:
			fh.store_line(str(part.copyright))
			fh.store_line("License: " + str(part.license))
	var licenses := Engine.get_license_info()
	for key in licenses:
		fh.store_line("\n" + key + "\n" + str(licenses[key]))
	fh.close()
	quit()
