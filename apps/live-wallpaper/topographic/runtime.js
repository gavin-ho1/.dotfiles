// No audio, pointer, stats, focus, or window-position inputs.
const canvas = document.querySelector('canvas');
const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false });
if (!gl) throw new Error('Topographic wallpapers require WebGL 2');
function compile(type, source) {
  const shader = gl.createShader(type);
  gl.shaderSource(shader, source);
  gl.compileShader(shader);
  if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
  return shader;
}
let program, timeUniform, resolutionUniform;
function setup() {
  program = gl.createProgram();
  gl.attachShader(program, compile(gl.VERTEX_SHADER, '#version 300 es\nin vec2 p;void main(){gl_Position=vec4(p,0,1);}'));
  gl.attachShader(program, compile(gl.FRAGMENT_SHADER, FRAG));
  gl.bindAttribLocation(program, 0, 'p');
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
  gl.useProgram(program);
  const buffer = gl.createBuffer();
  gl.bindBuffer(gl.ARRAY_BUFFER, buffer);
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1,-1,3,-1,-1,3]), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0);
  gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
  timeUniform = gl.getUniformLocation(program, 'iTime');
  resolutionUniform = gl.getUniformLocation(program, 'iResolution');
  resize();
}
function resize() {
  const scale = Math.min(devicePixelRatio, 1.5);
  canvas.width = Math.max(1, Math.round(innerWidth * scale));
  canvas.height = Math.max(1, Math.round(innerHeight * scale));
  gl.viewport(0, 0, canvas.width, canvas.height);
}
let visible = true, lost = false, previous = null, lastDraw = -Infinity, elapsed = 0;
// Pause drawing while the page is hidden.
window.liveWallpaperVisible = value => { visible = !!value; previous = null; };
addEventListener('resize', resize);
canvas.addEventListener('webglcontextlost', event => { event.preventDefault(); lost = true; });
canvas.addEventListener('webglcontextrestored', () => { setup(); lost = false; previous = null; });
setup();
function frame(ms) {
  requestAnimationFrame(frame);
  if (!visible || document.hidden || lost) { previous = null; return; }
  if (previous !== null) elapsed += Math.min(ms - previous, 100) / 1000;
  previous = ms;
  if (ms - lastDraw < 1000 / 24) return;
  lastDraw = ms;
  gl.uniform3f(resolutionUniform, canvas.width, canvas.height, 1);
  gl.uniform1f(timeUniform, elapsed);
  gl.drawArrays(gl.TRIANGLES, 0, 3);
}
requestAnimationFrame(frame);
