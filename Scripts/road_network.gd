class_name RoadNetwork
extends RefCounted

# ============================================================
# RED DE CAMINOS
# ============================================================
# Trabaja solo con celdas (Vector2i). Calcula distancias por
# caminos mediante BFS (busqueda en anchura), que en una cuadricula
# con pasos de costo 1 da la distancia mas corta.

# Direcciones de vecinos en 4 sentidos (no diagonales)
const DIRS = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]

# Conjunto de celdas de camino: Vector2i -> true
var _roads: Dictionary = {}


# Reemplaza la red completa. Se llama cada vez que cambian los edificios.
func set_roads(cells: Array) -> void:

	_roads.clear()

	for cell in cells:
		_roads[cell] = true


# Busca la tienda accesible mas cercana por caminos.
# stores: Array de Dictionary {"id": String, "cell": Vector2i}
# Devuelve {} si ninguna tienda es accesible, o bien:
# {"store_id": String, "steps": int, "path": Array[Vector2i]}
func find_closest_store(house_cell: Vector2i, stores: Array) -> Dictionary:

	var best: Dictionary = {}

	# La casa entra a la red por cualquier camino adyacente
	for start in _adjacent_roads(house_cell):

		var search := _bfs(start)
		var dist: Dictionary = search["dist"]
		var parent: Dictionary = search["parent"]

		for store in stores:

			# La tienda tambien se conecta por caminos adyacentes
			for access in _adjacent_roads(store["cell"]):

				if not dist.has(access):
					continue  # Sin ruta valida

				var steps: int = dist[access]

				if _is_better(steps, store["id"], best):
					best = {
						"store_id": store["id"],
						"steps": steps,
						"path": _build_path(parent, start, access),
					}

	return best


# ============================================================
# INTERNO
# ============================================================

# Desempate determinista: menos pasos gana; si empatan, el id menor
func _is_better(steps: int, store_id: String, best: Dictionary) -> bool:

	if best.is_empty():
		return true

	if steps != best["steps"]:
		return steps < best["steps"]

	return store_id < best["store_id"]


# BFS desde una celda de camino. Devuelve distancias y padres
# para poder reconstruir la ruta despues.
func _bfs(start: Vector2i) -> Dictionary:

	var dist := {start: 0}
	var parent := {}
	var queue: Array[Vector2i] = [start]
	var head := 0

	while head < queue.size():

		var cur: Vector2i = queue[head]
		head += 1

		for d in DIRS:

			var nxt: Vector2i = cur + d

			if _roads.has(nxt) and not dist.has(nxt):
				dist[nxt] = dist[cur] + 1
				parent[nxt] = cur
				queue.append(nxt)

	return {"dist": dist, "parent": parent}


# Reconstruye la ruta de start a end siguiendo los padres
func _build_path(parent: Dictionary, start: Vector2i, end: Vector2i) -> Array[Vector2i]:

	var path: Array[Vector2i] = [end]
	var cur: Vector2i = end

	while cur != start:
		cur = parent[cur]
		path.push_front(cur)

	return path


# Celdas de camino que tocan una celda (casa o tienda)
func _adjacent_roads(cell: Vector2i) -> Array[Vector2i]:

	var out: Array[Vector2i] = []

	for d in DIRS:
		if _roads.has(cell + d):
			out.append(cell + d)

	return out
