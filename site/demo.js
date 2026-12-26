// The demo plays a silent recording. It never requests a media device.
const demo = document.querySelector('.demo');
const clip = demo.querySelector('video');
const toggle = demo.querySelector('.motion');
const action = demo.querySelector('.trigger');
const timer = demo.querySelector('.timer');
const example = demo.querySelector('.words');
const reduced = matchMedia('(prefers-reduced-motion: reduce)');
const updateButton = () => {
  toggle.classList.toggle('playing', !clip.paused);
  toggle.setAttribute('aria-label', clip.paused ? 'Play demo' : 'Pause demo');
};
function play() {
  clip.play().catch(updateButton);
}
function tick() {
  const second = Math.floor(clip.currentTime);
  timer.textContent = '00:' + String(second).padStart(2, '0');
  const text = second < 3 ? 'What makes a lesson stick?' : 'Try explaining it to a friend.';
  if (example.textContent !== text) example.textContent = text;
}
function changeStep() {
  const mode = demo.querySelector('input:checked').id;
  action.setAttribute('aria-label', mode === 'record' ? 'See sample captions' : 'Simulate recording');
  if (mode === 'record' || mode === 'captions') clip.currentTime = 0;
  tick();
}
toggle.hidden = action.hidden = false;
toggle.addEventListener('click', () => clip.paused ? play() : clip.pause());
action.addEventListener('click', () => {
  const target = demo.querySelector(demo.querySelector('#record').checked ? '#captions' : '#record');
  target.click();
  if (target.id === 'captions') target.focus({preventScroll:true});
  if (!reduced.matches) play();
});
demo.addEventListener('change', changeStep);
clip.addEventListener('timeupdate', tick);
clip.addEventListener('play', updateButton);
clip.addEventListener('pause', updateButton);
reduced.addEventListener('change', () => { if (reduced.matches) clip.pause(); });
changeStep();
if (!reduced.matches) play();
