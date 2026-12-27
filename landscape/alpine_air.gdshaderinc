// Shared by the survey mesh and the little trees planted on it. Sample
// the same air column at their respective world heights to avoid a seam.
uniform vec3 solar=vec3(-.65,.58,-.49);
uniform float sunset=0.;
vec3 valley_light(vec3 lit,vec3 p,float dist,float cold,float mu,float forest,float breeze){
 float inversion=1.-smoothstep(-450.,410.,p.y);
 float low=smoothstep(284.,1840.,dist)*inversion;
 float shallow=1.-smoothstep(320.,1050.,p.y);
 float valley=exp(-abs(p.y+118.-94.*breeze)*.0038)*smoothstep(490.,2080.,dist);
 float path=dist*mix(.000120,.000039,cold)+.182*low+.16*valley
             +.32*smoothstep(7810.,11800.,dist);
 float air=1.-exp(-path*(1.+.18*sunset)-forest*.005*dist);
 float forward=mu*mu*mu*mu;
 vec3 mist=mix(vec3(.195,.395,.618),vec3(.185,.370,.685),cold);
 mist+=vec3(.27,.20,.14)*forward+vec3(.12,.124,.122)*valley;
 vec3 dusk=mix(vec3(.363,.243,.323),vec3(.217,.222,.439),cold);
 dusk+=vec3(1.2,.43,.108)*forward*(.32+.68*shallow)+vec3(.05,.024,.009)*valley;
 mist=mix(mist,dusk,sunset);
 mist=mix(mist,mix(vec3(.254,.405,.404),vec3(.242,.243,.428),sunset),forest);
 return mix(lit,mist,air);
}
