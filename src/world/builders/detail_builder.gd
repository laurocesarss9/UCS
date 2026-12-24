class_name DetailBuilder
extends RefCounted
## Monta a camada de detalhe de uma célula (postes, árvores, objetos, peças dos planos de quadra,
## mobília das lojas com interior, detalhes das casas da comunidade, postes e fios, painéis dos
## letreiros) e devolve só dados:
## arrays de malha por material, descrições de colisão e letreiros. Não cria nós nem recursos,
## então roda numa thread do WorkerThreadPool. O CellStreamer transforma o resultado em nós.
##
## Pré-requisito: PropBuilder.sphere_arrays() já chamado no thread principal (cache estático).


static func build_cell(layout: CityLayout, items: Dictionary) -> Dictionary:
	var t0 := Time.get_ticks_usec()
	var b := CellBatcher.new()
	b.single = true
	var counts := PropBuilder.build_items(layout, b, items)
	var fav := layout.favela
	if fav != null and fav.hill != null:
		for i: int in items.get("houses", []):
			FavelaBuilder.build_house_detail(layout, b, fav.houses[i])
		for i: int in items.get("poles", []):
			FavelaBuilder.build_pole(b, fav.poles[i])
		for i: int in items.get("wires", []):
			FavelaBuilder.build_wire(b, fav.wires[i])
	for i: int in items.get("pieces", []):
		PieceBuilder.near(b, layout.pieces[i])
	for i: int in items.get("shops", []):
		ShopBuilder.furnish(b, layout.shops[i])
	for i: int in items.get("signs", []):
		b.add_sign(layout.signs[i])
	SignBuilder.panels(b, b.signs)
	var out := b.extract()
	out["counts"] = counts
	out["build_us"] = Time.get_ticks_usec() - t0
	return out
