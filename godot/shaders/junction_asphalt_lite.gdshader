shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert, specular_disabled;

// Phone / low preset build of junction_asphalt: the detail branches are compiled out and lighting is plain Lambert
#define LITE_GFX
#include "res://shaders/junction_asphalt.gdshaderinc"
