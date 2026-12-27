shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// RGB is square-root encoded to preserve the soft blacks in the wood and tyres.
// Alpha holds cosine-weighted hemisphere visibility on the model at rest.
uniform sampler2D paint_map : hint_default_white, repeat_enable, filter_linear_mipmap_anisotropic;
uniform float metal = 0.0;
uniform float rough = 0.55;
uniform int surface_type = 0;
uniform bool textured = false;
instance uniform vec4 response = vec4(0.0);
varying vec3 local_coords;

float grain(vec2 p){
	vec3 g=fract(vec3(p.xyx)*vec3(.1031,.11369,.13787));
	g+=dot(g,g.yzx+19.19);
	return fract((g.x+g.y)*g.z);
}

void vertex(){
	local_coords=VERTEX;
	if(surface_type==6){
		float a=UV.x;
		float twist=-response.y*.11+response.z*.24;
		float ripple=sin(11.0*a-21.0*response.x+2.0*VERTEX.y)*(.024+response.y*.10)*a;
		vec2 edge=VERTEX.xz-vec2(.012,.938);
		float cr=cos(twist),sr=sin(twist);
		VERTEX.xz=mat2(vec2(cr,sr),vec2(-sr,cr))*edge+vec2(.012-.54*ripple,.938+ripple);
		VERTEX.y+=(.018*sin(13.0*a-12.0*response.x)+.06*response.w)*a;
		NORMAL.x+=cos(11.0*a-21.0*response.x+2.0*VERTEX.y)*(.16+response.y*.72)*a;
		NORMAL=normalize(NORMAL);
	}
	if(surface_type==7){
		float a=clamp((VERTEX.z-.903)/1.12,0.0,1.0);
		VERTEX.x+=a*a*((.08+.12*response.y)*sin(6.0*response.x-4.0*a)-response.z*.39);
		VERTEX.y+=a*a*(sin(11.0*response.x-6.0*a)*(.023+response.y*.047)+max(-.042,response.w*.15));
		VERTEX.z-=.073*a*a*abs(response.z);
	}
}

// A screen derivative of height yields surface gradients without needing
// tangent seams on the turned metal and the curved hull planks.
vec3 relief(vec3 n, vec3 pos, float height, float power){
	vec3 dpdx=dFdx(pos),dpdy=dFdy(pos);
	vec3 r1=cross(dpdy,n);
	vec3 r2=cross(n,dpdx);
	float det=dot(dpdx,r1);
	vec3 slope=dFdx(height)*r1+dFdy(height)*r2;
	vec3 offset=power*slope*sign(det)/max(abs(det),1e-8);
	return normalize(n-offset/max(1.0,length(offset)*5.25));
}

void fragment(){
	vec3 coat=COLOR.rgb*COLOR.rgb;
	vec3 ink=vec3(1.0);
	if(textured)ink=texture(paint_map,UV).rgb;
	float access=mix(.14,1.0,COLOR.a);
	ALBEDO=coat*ink;
	EMISSION=ALBEDO*(.059+.108*pow(1.-abs(dot(NORMAL,VIEW)),3.))*access;
	ROUGHNESS=rough;
	METALLIC=metal;
	if(textured){
		float amplitude=0.0;
		if(surface_type==3)amplitude=.00046;
		else if(surface_type==4)amplitude=.0026;
		else if(surface_type==10)amplitude=.00028;
		NORMAL=relief(NORMAL,VERTEX,ink.r,amplitude);
	}
	AO=access;
	AO_LIGHT_AFFECT=.23;
	SPECULAR=.42;
	if(surface_type==1){
		vec2 p=local_coords.xy+local_coords.zy*vec2(.57,.32);
		float pores=(grain(floor(p*490.0))-.5)*(1.0-smoothstep(.0018,.008,length(fwidth(p))));
		ALBEDO*=1.0+pores*vec3(.071,.05,.048);
		NORMAL=normalize(NORMAL+vec3(pores*.035,-.026*pores,0.));
		ROUGHNESS=.575+pores*.116;
		SPECULAR=.32;
		if(response.w>.5){
			float noise=sin(local_coords.x*24.+local_coords.y*31.)*.055+.034*cos(42.*local_coords.z-23.*local_coords.y)+.078*grain(floor(local_coords.xy*160.));
			float ash=smoothstep(1.53,1.96,local_coords.y-local_coords.z*.07+noise);
			ALBEDO=mix(ALBEDO,vec3(.012,.008,.009)+grain(floor(local_coords.xy*198.))*.014,ash*.99);
			ROUGHNESS+=.22*ash;
			SPECULAR-=.21*ash;
		}
		SSS_STRENGTH=.12;
		RIM=.11;
		RIM_TINT=.78;
	} else if(surface_type==2){
		ROUGHNESS=.249;
		ALBEDO*=.84;
		CLEARCOAT=.07;
		CLEARCOAT_ROUGHNESS=.14;
		SPECULAR=.23;
		AO=mix(access,1.0,.46);
	} else if(surface_type==3){
		ROUGHNESS=clamp(rough*ink.r+(.853-ink.r)*.65+.10*(1.0-access),.18,.84);
		ALBEDO*=.81+.19*access;
	} else if(surface_type==4){
		ROUGHNESS=clamp(rough*ink.g+.084,.39,.94);
	} else if(surface_type==5){
		EMISSION=vec3(1.0,.025,.004)*(.013+response.x*3.4);
	} else if(surface_type==8){
		EMISSION=coat*ink*1.2;
		ALBEDO*=.06;
	} else if(surface_type==9){
		EMISSION=response.xyz;
		ALBEDO*=.08;
	} else if(surface_type==10){
		ROUGHNESS=clamp(rough*ink.r+.07,.68,.93);
		SPECULAR=.26;
	}
}
