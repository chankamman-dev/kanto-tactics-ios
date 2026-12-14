import {label} from './module.js';
const root=document.documentElement;
const status = await (await fetch('./data.json')).json();
const count=Number(localStorage.getItem('launches')||0)+1;
localStorage.setItem('launches',String(count));
root.dataset.count=count;
root.dataset.taps=0;
document.querySelector('button').onclick=e=>{e.target.innerText=++root.dataset.taps};
document.querySelector('b').innerText=label+' · '+count;
function measure(){document.querySelector('output').innerText=innerWidth+' × '+innerHeight}
window.addEventListener('resize',measure);
measure();
root.dataset.ready=status.result;
