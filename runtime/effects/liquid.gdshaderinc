// A small clear drop. A dark interior, a fine Fresnel edge and a narrow
// reflection of the bright sky between the trees let it read against dirt.
vec4 drop_finish(vec3 view,vec3 n,vec3 mix_in,float variance){
 float fresnel=pow(1.-clamp(dot(view,n),0.,1.),2.);
 vec3 r=reflect(-view,n);
 float sky=smoothstep(.19,.69,r.y+.21*r.x);
 float fleck=pow(max(0.,dot(r,normalize(vec3(-.47,.59,.66)))),12.);
 vec3 tint=mix(mix_in*.42,vec3(.422,.452,.46),.51*sky);
 tint+=vec3(.21,.231,.27)*fresnel;
 float light=(.42+.72*variance)*sky;
 tint+=vec3(.97,1.03,1.12)*(.81*fleck+.16*light);
 return vec4(tint,.21+.33*fresnel+.24*sky+.24*fleck);
}
