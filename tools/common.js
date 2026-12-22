const $ = id => document.getElementById(id);
function say(id, text) { $(id).textContent = text; }
function link(id, blob, name, note) {
  const box = $(id); box.textContent = note ? note + '\n' : '';
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob); a.download = name; a.textContent = 'Download ' + name;
  box.appendChild(a);
}
function loadImage(file) {
  return new Promise((ok, no) => {
    if (!file) return no(new Error('Pehle file chunein'));
    const i = new Image();
    i.onload = () => ok(i);
    i.onerror = () => no(new Error('Ye image khul nahi rahi'));
    i.src = URL.createObjectURL(file);
  });
}
const toBlob = (c, type, q) => new Promise(ok => c.toBlob(ok, type, q));
