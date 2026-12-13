shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,blend_mix;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
uniform float clock_s=0.;
varying float fade;
void vertex(){
 float life=fract(COLOR.r+clock_s*(.51+.33*COLOR.a));
 fade=(1.-exp(-19.*life))*(1.-smoothstep(.21,1.,life));
 vec3 pt=VERTEX;
 float span=COLOR.g*(.91+1.61*life);
 pt+=vec3(-.46-.52*COLOR.r,.96+COLOR.g*.89,COLOR.a-.51)*life;
 VERTEX=pt+INV_VIEW_MATRIX[0].xyz*UV.x*span+INV_VIEW_MATRIX[1].xyz*UV.y*span;
}
void fragment(){
 vec3 cloud=texture(weather,UV*.17+COLOR.ar+vec2(.013,-.043)*clock_s).rgb;
 float rho=clamp(1.-dot(UV,UV),0.,1.);
 ALBEDO=vec3(.553,.683,.759);
 ALPHA=rho*rho*fade*COLOR.b*smoothstep(.07,.57,cloud.r+.27*cloud.g-.21)*.257;
}
