class_name FrameCost
extends RefCounted
## Quanto um quadro custa na CPU, medido no relógio: média e pior caso de uma série. Os monitores de
## tempo da engine não servem para isso: guardam só o pior quadro do último segundo.


## `each` roda antes de cada quadro (o robô que corre atrás, o que atira). Devolve {"medio", "pior"} em ms.
static func measure(tree: SceneTree, frames: int, each: Callable = Callable()) -> Dictionary:
	var worst := 0
	var start := Time.get_ticks_usec()
	var last := start
	for i in frames:
		if each.is_valid():
			each.call()
		await tree.process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		last = now
	return {"medio": (last - start) / 1000.0 / frames, "pior": worst / 1000.0}
