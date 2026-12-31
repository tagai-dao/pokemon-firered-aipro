shader_type canvas_item;
render_mode unshaded;
uniform float age = 0.0;
uniform float aspect=1.7778;
uniform vec4 west : source_color = vec4(.80,.245,.136,1.);
uniform vec4 east : source_color = vec4(.064,.48,.53,1.);
uniform float bar = 1.;
const vec3 line_ink = vec3(.061,.12,.171);
const vec3 gilt=vec3(1.,.823,.465);

float ridge(float phase){
	float u = phase*1.7;
	return sin(u)+.52*cos(2.34*u)+.42*sin(3.61*u)+.13*cos(9.22*u)+.086*cos(18.1*u);
}

float stroke(float x,float d){
	return 1.-smoothstep(d,d+.00145,abs(x));
}

void fragment(){
	vec2 uv=UV;
	float k=uv.x-.5+(uv.y-.426)*.171;
	float side=step(.0,k);
	float dir=2.*side-1.;
	float t=smoothstep(.0,1.22,age);
	float x=uv.x*aspect;
	float y=uv.y;
	vec3 hue=mix(west.rgb,east.rgb,side);
	vec3 base=mix(line_ink*.76,hue,.63);
	float beat=exp(-abs(age-.94)*6.8);
	vec2 ring=(uv-vec2(.244+.512*side,.339))*vec2(aspect,1.);
	float d=length(ring);
	float narrow=1.-smoothstep(.59,1.28,aspect);
	float disk=(.303+.051*t)*mix(1.,min(1.,aspect*.506),narrow);
	vec3 fog=mix(vec3(1.,.79,.503),vec3(.788,.924,.867),side);
	vec3 col=mix(base,hue,smoothstep(-.09,.53,y));
	col+=fog*exp(-d*3.71)*.54;
	col=mix(col,mix(hue,fog,.81),.62*(1.-smoothstep(disk,disk+.002,d)));
	col+=fog*(stroke(d-disk,.0019)+stroke(d-disk-.014,.0004))*.472;
	col+=gilt*stroke(d-disk-.076,.00072)*.31;
	float edge=sin(120.*atan(ring.y,ring.x));
	col+=gilt*step(.71,edge)*stroke(d-disk-.043,.008)*.43;
	float cloud=sin(94.*y+ridge(x*1.18+t*.116)*.95);
	col+=fog*.054*smoothstep(.3,1.,cloud)*smoothstep(.16,.56,y);
	for(int i=0;i<4;i++){
		float z=float(i);
		float p=x*3.21+side*3.7+z*24.1+dir*(1.-t)*(.012+z*.087);
		float shore=.397+z*.112+.068*ridge(p)+.024*ridge(3.52*p);
		float dist=y-shore;
		vec3 hill=mix(hue*.69+fog*.31,line_ink*.77,.27+z*.155);
		hill+=.16*fog*(1.-smoothstep(.0,.193,dist));
		col=mix(col,hill,smoothstep(-.002,.0018,dist));
		col+=gilt*stroke(dist,.00073)*.215;
	}
	float fade=smoothstep(.46,.86,y);
	col=mix(col,line_ink*.56,fade*.945);
	float split=abs(k)*min(aspect,2.5);
	col=mix(col,vec3(.047,.096,.144),.97*(1.-smoothstep(.009,.012,split)));
	col+=gilt*(stroke(split-.012,.00115)*.8+stroke(split-.018,.00026)*.71);
	col+=gilt*(.14+beat*.58)*exp(-split*14.);
	col+=gilt*beat*.23*exp(-abs(y-.45)*8.6);
	float grain=fract(52.982*fract(dot(FRAGCOORD.xy,vec2(.06711056,.00583715))))-.5;
	col+=grain*.018;
	col*=1.-.38*smoothstep(.57,.80,length(uv-vec2(.5,.414)));
	float edge_h=min(y,1.-y);
	col=mix(line_ink*.54,col,smoothstep(.013*bar,.014*bar,edge_h));
	col+=gilt*stroke(edge_h-.015*bar,.00036)*.73;
	COLOR=vec4(col,1.)*COLOR;
}
