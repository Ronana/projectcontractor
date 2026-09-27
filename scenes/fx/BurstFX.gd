class_name BurstFX
extends CPUParticles2D
## One-shot particle burst (CPU particles work on the GL Compatibility
## renderer) that frees itself when finished. Use BurstFX.spawn().

## Adds a burst of `amount` particles in `color` at `pos` (in the parent's
## coordinates) and returns it.
static func spawn(parent: Node, pos: Vector2, color: Color, amount: int = 16) -> BurstFX:
	var fx := BurstFX.new()
	fx.position             = pos
	fx.color                = color
	fx.amount               = amount
	fx.one_shot             = true
	fx.explosiveness        = 0.9
	fx.lifetime             = 0.6
	fx.direction            = Vector2.UP
	fx.spread               = 180.0
	fx.initial_velocity_min = 120.0
	fx.initial_velocity_max = 260.0
	fx.gravity              = Vector2(0, 500)
	fx.scale_amount_min     = 3.0
	fx.scale_amount_max     = 6.0
	fx.emitting             = true
	parent.add_child(fx)
	fx.get_tree().create_timer(fx.lifetime + 0.2).timeout.connect(fx.queue_free)
	return fx
