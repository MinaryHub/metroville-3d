shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert, specular_disabled;

// Phone / low preset build of skyscraper_interior: the detail branches are compiled out and lighting is plain Lambert
#define LITE_GFX
#include "res://shaders/skyscraper_interior.gdshaderinc"
