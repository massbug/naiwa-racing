shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
uniform float forest=0.;
uniform float cloud_time;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
varying vec3 colour;
void vertex(){
 // Distant stands have depth and parallax, with no view-facing cards.
 float height=VERTEX.y;
 float seed=INSTANCE_CUSTOM.w;
 VERTEX.x+=height*(.21*seed+.083*sin(7.*height+seed*6.));
 VERTEX.z+=.183*seed*seed*height;
 VERTEX.y+=.037*sin(9.*VERTEX.x+VERTEX.z*4.33+seed);
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 vec3 light=normalize(vec3(-.86,.77,-.37));
 vec3 n=mat3(MODEL_MATRIX)*vec3(NORMAL.x,.067*NORMAL.y,NORMAL.z);
 n=normalize(n);
 float key=max(.0,dot(n,light));
 float a=smoothstep(.029,.78,height);
 vec3 d=p-CAMERA_POSITION_WORLD;
 float dist=max(1.,length(d));
 float mu=max(0.,dot(d/dist,light));
 float low=1.-smoothstep(-540.,390.,p.y);
 float basin=smoothstep(473.,1889.,dist)*low;
 float cold=smoothstep(215.,1050.,p.y);
 float path=dist*(.000115-.000079*cold)+.215*basin;
 float air=1.-exp(-path-forest*.005*dist);
 vec3 haze=mix(vec3(.236,.392,.563),vec3(.24,.420,.69),cold);
 haze+=vec3(.248,.187,.141)*pow(mu,5.)+vec3(.059,.043,.033)*basin;
 haze=mix(haze,vec3(.321,.394,.381),forest);
 vec3 cover=textureLod(weather,(p.xz+vec2(.94,.27)*cloud_time)*.00027+.27,2.).rgb;
 float shadow=smoothstep(.43,.70,cover.r+.29*(cover.g-.5));
 vec3 ambient=vec3(.0089,.019,.0191);
 vec3 diffuse=vec3(.056,.088,.047)*key;
 vec3 tree=(ambient+diffuse)*INSTANCE_CUSTOM.rgb*(.41+.83*a);
 tree*=1.-.47*shadow;
 colour=mix(tree,haze,air);
}
void fragment(){ALBEDO=colour;}
