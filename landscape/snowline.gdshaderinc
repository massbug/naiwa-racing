// Metres relative to the pass start. Below the catchment, only high
// outcrops remain frozen. Never project snow into the tunnel or the village.
float snowline(vec3 p){
 return smoothstep(-83.,-6.,p.y+.018*(p.z+418.))*smoothstep(-815.,-527.,p.z);
}

