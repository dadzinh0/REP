import { STORE_KEY, muscles, makeInitialState, validateBackup, createWorkout, weekVolume, parseRepRange, progressionSuggestion, returnSession } from './core.js';

const app = document.querySelector('#app');
const dialog = document.querySelector('#dialog');
const importFile = document.querySelector('#import-file');
const tabItems = [['workout', '◉', 'WORKOUT'], ['program', '▤', 'PROGRAM'], ['history', '↗', 'HISTORY'], ['settings', '⚙', 'SETTINGS']];
let page = 'workout';
let storageWarning = '';
let storageLocked = false;
let timerInterval;
let lastNotifiedTimer = '';
let wakeLock = null;
let wakeLockRequested = false;
let state = loadState();

function loadState() {
  try {
    const raw = localStorage.getItem(STORE_KEY);
    if (!raw) return makeInitialState();
    const data = JSON.parse(raw);
    if (validateBackup(data) && data.programs.some(p => p.id === data.activeProgramId)) return normalizeState(data);
  } catch (error) { console.error('REP could not read saved workout data.', error); }
  storageWarning = 'REP could not read saved data. Your workouts have not been deleted; export a backup before changing devices or clearing Safari data.';
  storageLocked = true;
  return makeInitialState();
}

function normalizeState(data) {
  const defaults = makeInitialState();
  return { ...defaults, ...data, preferences: { ...defaults.preferences, ...data.preferences, exerciseSettings: { ...defaults.preferences.exerciseSettings, ...data.preferences.exerciseSettings } } };
}

function save() {
  if (storageLocked) return false;
  try {
    localStorage.setItem(STORE_KEY, JSON.stringify(state));
    storageWarning = '';
    return true;
  } catch (error) {
    storageWarning = 'REP could not save this change. Free some iPhone storage, export a backup, and try again.';
    console.error('REP could not save workout data.', error);
    return false;
  }
}

function update(fn, rerender = true) {
  const draft = structuredClone(state);
  fn(draft);
  state = draft;
  save();
  if (rerender) render();
}

function esc(value = '') {
  return String(value).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);
}

function fmtDate(value, options = { weekday: 'short', month: 'short', day: 'numeric' }) {
  return new Date(value).toLocaleDateString(undefined, options);
}

function getProgram() { return state.programs.find(p => p.id === state.activeProgramId) || state.programs[0]; }
function allExercises() {
  const all = new Map();
  for (const program of state.programs) for (const day of program.days) for (const exercise of day.exercises) if (!all.has(exercise.id)) all.set(exercise.id, exercise);
  for (const exercise of state.preferences.returnExercises || []) if (!all.has(exercise.id)) all.set(exercise.id, exercise);
  for (const workout of state.history) for (const exercise of workout.exercises) if (!all.has(exercise.exerciseId)) all.set(exercise.exerciseId, { id: exercise.exerciseId, name: exercise.name, muscle: exercise.muscle, sets: exercise.targetSets, reps: exercise.targetReps, rest: exercise.rest, increment: exercise.increment });
  return [...all.values()];
}
function workoutProgram() { return state.programs.find(p => p.id === state.activeWorkout?.programId) || getProgram(); }
function getTimerRemaining(timer = state.activeWorkout?.timer) {
  if (!timer) return null;
  if (timer.paused) return Math.max(0, timer.remainingMs || 0);
  return Math.max(0, timer.endAt - Date.now());
}
function clock(ms) {
  const sec = Math.ceil(Math.max(0, ms) / 1000);
  return `${Math.floor(sec / 60)}:${String(sec % 60).padStart(2, '0')}`;
}

function setTheme() {
  const theme = state.preferences.theme;
  const dark = theme === 'dark' || (theme === 'system' && matchMedia('(prefers-color-scheme: dark)').matches);
  document.documentElement.dataset.theme = dark ? 'dark' : 'light';
  document.querySelector('meta[name="theme-color"]').content = dark ? '#111111' : '#f5f5f3';
}

function getNextDay(program = getProgram()) {
  if (!program.days.length) return null;
  const last = state.history.find(w => w.programId === program.id);
  const i = last ? program.days.findIndex(d => d.id === last.dayId) : -1;
  return program.days[(i + 1) % program.days.length];
}

function avgWeightAndReps(exercise) {
  const list = (exercise?.sets || []).filter(s => !s.warmup && s.status === 'completed');
  if (!list.length) return null;
  return list.map(s => `${esc(s.weight || '—')} kg × ${esc(s.reps || '—')}`).join(' · ');
}

function previousFor(id, history = state.history) {
  for (const workout of history) {
    const found = workout.exercises.find(exercise => exercise.exerciseId === id);
    if (found) return { workout, exercise: found };
  }
  return null;
}

function effectiveExerciseSettings(exercise) {
  const saved = state.preferences.exerciseSettings[exercise.id] || {};
  const defaultRest = exercise.id === 'barbell-bench-press' ? 180 : exercise.kind === 'compound' ? state.preferences.restCompound : state.preferences.restIsolation;
  return { rest: saved.rest ?? defaultRest ?? exercise.rest, increment: saved.increment ?? exercise.increment };
}

function storageNotice() { return storageWarning ? `<div class="warning" role="alert">${esc(storageWarning)}</div>` : ''; }

function render() {
  setTheme();
  document.body.classList.toggle('timer-active', Boolean(state.activeWorkout?.timer));
  app.innerHTML = `<div class="shell">
    <header class="topbar"><div class="brand"><span class="brand-mark">R</span>REP</div><div class="top-date">${fmtDate(Date.now(), { month: 'long', day: 'numeric' })}</div></header>
    ${storageNotice()}
    <main>${page === 'workout' ? renderWorkout() : page === 'program' ? renderProgram() : page === 'history' ? renderHistory() : renderSettings()}</main>
  </div>
  ${renderTimerDock()}
  <nav class="nav" aria-label="Main navigation"><div class="nav-inner">${tabItems.map(([id, icon, title]) => `<button class="nav-btn ${page === id ? 'active' : ''}" data-action="navigate" data-page="${id}" aria-current="${page === id ? 'page' : 'false'}"><span class="nav-icon" aria-hidden="true">${icon}</span><span>${title}</span></button>`).join('')}</div></nav>`;
  if (!timerInterval) timerInterval = setInterval(tickTimer, 500);
}

function renderWorkout() {
  if (state.activeWorkout) return renderActiveWorkout();
  const program = getProgram();
  const day = getNextDay(program);
  const last = state.history[0];
  const volume = program ? weekVolume(program) : { days: 0, slots: 0, sets: 0, byMuscle: {} };
  return `<h1 class="page-heading">Ready when you are.</h1><p class="page-sub">Your training stays on this device, even without a signal.</p>
    ${program && day ? `<section class="hero-workout"><div class="hero-overline">NEXT SESSION · ${esc(program.name)}</div><h2 class="hero-title">${esc(day.name)}</h2><div class="hero-meta">${day.exercises.length} exercises · ${day.exercises.reduce((n, e) => n + Number(e.sets), 0)} working sets</div><div class="hero-actions"><button class="btn btn-primary" data-action="start-day" data-day="${esc(day.id)}">Start workout</button><button class="btn btn-dark" data-action="choose-workout">Choose day</button></div></section>` : `<section class="panel"><div class="empty">Create a program to start your first workout.</div><button class="btn btn-primary btn-full" data-action="navigate" data-page="program">Set up a program</button></section>`}
    ${state.activeWorkout ? '' : state.preferences.returnEnabled ? `<div class="panel" style="margin-top:12px"><div class="list-row"><div><div class="row-title">Return session · Week ${state.preferences.returnWeek}</div><div class="row-sub">A lower volume Push session with room to recover.</div></div><button class="btn btn-small btn-ghost" data-action="start-return">Start</button></div><div class="row-sub">Suggested effort: 4–5 reps in reserve</div></div>` : ''}
    <div class="stats"><div class="stat"><div class="stat-value">${volume.days}</div><div class="stat-label">TRAINING DAYS</div></div><div class="stat"><div class="stat-value">${volume.slots}</div><div class="stat-label">EXERCISES</div></div><div class="stat"><div class="stat-value">${volume.sets}</div><div class="stat-label">WEEKLY SETS</div></div></div>
    <h2 class="section-label">Your training</h2><div class="panel"><div class="list-row"><div><div class="row-title">${esc(program?.name || 'No program')}</div><div class="row-sub">${state.preferences.sessionsPerWeek} sessions a week · ${esc(state.preferences.weightUnit)}</div></div><button class="btn btn-small btn-ghost" data-action="navigate" data-page="program">Open</button></div><div class="list-row"><div><div class="row-title">Last session</div><div class="row-sub">${last ? `${esc(last.dayName)} · ${fmtDate(last.startedAt)}` : 'No completed sessions yet'}</div></div>${last ? `<button class="btn btn-small btn-ghost" aria-label="View last session" data-action="view-history" data-id="${esc(last.id)}">View</button>` : ''}</div></div>
    <div class="button-row" style="margin-top:12px"><button class="btn btn-ghost btn-small" data-action="navigate" data-page="program">Manage programs</button><button class="btn btn-ghost btn-small" data-action="navigate" data-page="history">View history</button></div>`;
}

function renderActiveWorkout() {
  const workout = state.activeWorkout;
  const total = workout.exercises.reduce((n, e) => n + e.sets.filter(s => !s.warmup && s.status === 'completed').length, 0);
  const planned = workout.exercises.reduce((n, e) => n + e.sets.filter(s => !s.warmup).length, 0);
  return `<h1 class="page-heading">${esc(workout.dayName)}</h1><p class="page-sub">${esc(workout.programName)} · Started ${new Date(workout.startedAt).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })}</p>
    <div class="panel" style="display:flex;align-items:center;justify-content:space-between;gap:8px"><div><div class="row-title">${total} / ${planned} sets complete</div><div class="row-sub">Your workout saves as you go.</div></div><button class="btn btn-small btn-ghost" data-action="finish-workout">Finish</button></div>
    ${workout.exercises.map((exercise, i) => renderExercise(exercise, i)).join('')}
    <section class="panel"><label class="field"><span class="field-label">Workout notes</span><textarea data-note="workout" placeholder="Anything worth remembering?">${esc(workout.notes)}</textarea></label></section>
    <div class="workout-footer"><button class="btn btn-primary btn-full" data-action="finish-workout">Finish workout</button></div>`;
}

function renderExercise(exercise, index) {
  const previous = previousFor(exercise.exerciseId);
  const prevSummary = previous && avgWeightAndReps(previous.exercise);
  const suggestion = progressionSuggestion(exercise.exerciseId, state.history, exercise.targetReps, exercise.increment);
  const count = exercise.sets.filter(s => !s.warmup).length;
  const loadLabel = exercise.loadType === 'assisted' ? 'Assist' : exercise.loadType === 'bodyweight' ? 'Body kg' : 'Weight';
  return `<section class="exercise-card" id="exercise-${index}">
    <div class="exercise-head"><div><h2 class="exercise-name">${esc(exercise.name)} ${exercise.skipped?'<span class="tag">SKIPPED</span>':''}</h2><div class="exercise-target">${esc(exercise.targetSets)} × ${esc(exercise.targetReps)} · ${esc(exercise.muscle || 'Other')}</div></div><button class="icon-btn" aria-label="Exercise options for ${esc(exercise.name)}" data-action="exercise-options" data-index="${index}">···</button></div>
    ${prevSummary ? `<div class="progression">Last · <strong>${prevSummary}</strong> <span>(${fmtDate(previous.workout.startedAt)})</span></div>` : '<div class="progression">Previous performance · No sets logged yet</div>'}
    ${suggestion ? `<div class="suggestion"><span>All sets hit the top of the range. Try ${suggestion.weight} kg.</span><button class="btn btn-small btn-ghost" data-action="apply-progression" data-index="${index}" data-weight="${suggestion.weight}">Apply</button></div>` : ''}
    <div class="sets-head"><span>SET</span><span>${loadLabel} (${esc(state.preferences.weightUnit)})</span><span>REPS</span><span>DONE</span><span></span></div>
    ${exercise.sets.map((set, si) => `<div class="set-row ${set.status === 'completed' ? 'is-done' : ''}"><span class="set-num">${set.warmup ? 'W' : exercise.sets.slice(0, si).filter(s => !s.warmup).length + 1}</span><input type="number" inputmode="decimal" min="0" step="0.5" aria-label="${loadLabel} for set ${si + 1} of ${esc(exercise.name)}" placeholder="—" value="${esc(set.weight)}" data-set-field="weight" data-ex="${index}" data-set="${si}"><input type="number" inputmode="numeric" min="0" step="1" aria-label="Reps for set ${si + 1} of ${esc(exercise.name)}" placeholder="${esc(parseRepRange(exercise.targetReps).low || '—')}" value="${esc(set.reps)}" data-set-field="reps" data-ex="${index}" data-set="${si}"><button class="set-state ${set.status === 'completed' ? 'complete' : set.status === 'failed' ? 'failed' : set.status === 'skipped' ? 'skipped' : ''}" aria-label="${set.status === 'completed' ? 'Mark pending' : 'Complete'} set ${si + 1}" data-action="complete-set" data-index="${index}" data-set="${si}">${set.status === 'completed' ? '✓' : set.status === 'failed' ? '×' : set.status === 'skipped' ? '–' : '○'}</button><button class="icon-btn" aria-label="Change status of set ${si + 1}" data-action="set-options" data-index="${index}" data-set="${si}">···</button></div>${exercise.rirEnabled && !set.warmup ? `<div class="field-grid" style="margin:7px 0 1px"><label class="field" style="margin:0"><span class="field-label">RIR · optional</span><input type="number" min="0" max="10" inputmode="numeric" placeholder="—" value="${esc(set.rir ?? '')}" data-set-field="rir" data-ex="${index}" data-set="${si}"></label><div></div></div>` : ''}`).join('')}
    <div class="set-tools"><span class="row-sub">${count} working set${count === 1 ? '' : 's'}</span><div><button class="mini-link" data-action="add-set" data-index="${index}">+ Set</button><button class="mini-link" data-action="remove-set" data-index="${index}">− Set</button><button class="mini-link" data-action="add-warmup" data-index="${index}">+ Warm-up</button><button class="mini-link" data-action="toggle-rir" data-index="${index}">${exercise.rirEnabled?'Hide RIR':'RIR'}</button></div></div>
  </section>`;
}

function renderTimerDock() {
  const timer = state.activeWorkout?.timer;
  if (!timer) return '';
  const remaining = getTimerRemaining(timer);
  const done = remaining <= 0;
  return `<section class="timer-dock ${done ? 'done' : ''}" role="timer" aria-live="off"><div><div class="timer-label">${done ? 'REST COMPLETE' : `REST · ${esc(timer.exerciseName)} · SET ${timer.setNumber}`}</div><div class="timer-time">${done ? 'Ready' : clock(remaining)}</div></div><div class="timer-controls">${done ? '' : `<button data-action="timer-adjust" data-seconds="30" aria-label="Add 30 seconds">+30</button><button data-action="timer-adjust" data-seconds="-30" aria-label="Subtract 30 seconds">−30</button><button data-action="timer-pause">${timer.paused ? '▶' : 'Ⅱ'}</button>`}<button data-action="timer-restart" aria-label="Restart rest timer">↻</button><button data-action="timer-skip">Skip</button></div></section>`;
}

function renderProgram() {
  const program = getProgram();
  const metrics = weekVolume(program);
  const activeCount = state.programs.length;
  const weekStart = Date.now() - 7 * 86400000;
  const completed = state.history.filter(w => w.startedAt >= weekStart).flatMap(w => w.exercises.flatMap(e => e.sets.filter(s => !s.warmup && s.status === 'completed').map(() => e.muscle)));
  const actual = Object.fromEntries(muscles.map(m => [m, completed.filter(x => x === m).length]));
  return `<h1 class="page-heading">Your program.</h1><p class="page-sub">Routines are editable. Exercise history stays linked when routines change.</p>
    <div class="field"><label for="program-select">ACTIVE ROUTINE · ${activeCount} SAVED</label><select class="select" id="program-select">${state.programs.map(p => `<option value="${esc(p.id)}" ${p.id === program.id ? 'selected' : ''}>${esc(p.name)}</option>`).join('')}</select></div>
    <div class="panel"><div class="row-title">Planned weekly volume</div><div class="row-sub">${metrics.days} training days · ${metrics.slots} exercise slots · ${metrics.sets} working sets</div>${Object.entries(metrics.byMuscle).filter(([, n]) => n > 0).map(([muscle, n]) => `<div class="volume-row"><span>${esc(muscle)}</span><div class="volume-track"><div class="volume-fill" style="width:${Math.min(100, n / Math.max(18, metrics.sets) * 100)}%"></div></div><span class="volume-num">${n}</span></div>`).join('')}</div>
    <div class="panel" style="margin-top:10px"><div class="row-title">Actual · Last 7 days</div><div class="row-sub">${completed.length} completed working sets logged. Planned numbers above are not counted as completed volume.</div>${Object.entries(actual).filter(([,n])=>n>0).map(([muscle,n])=>`<div class="list-row"><div class="row-title">${esc(muscle)}</div><span class="tag">${n} sets</span></div>`).join('')}</div>
    <div class="button-row" style="margin-top:12px"><button class="btn btn-primary btn-small" data-action="program-create">+ New program</button><button class="btn btn-ghost btn-small" data-action="program-rename">Rename</button><button class="btn btn-ghost btn-small" data-action="program-duplicate">Duplicate</button><button class="btn btn-danger btn-small" data-action="program-delete" ${activeCount < 2 ? 'disabled title="Keep at least one program"' : ''}>Delete</button></div>
    ${program.days.map((day, index) => `<section class="day-card"><div class="day-header"><div><div class="day-name">${esc(day.name)}</div><div class="row-sub">${day.exercises.length} exercises · ${day.exercises.reduce((n,e)=>n+Number(e.sets),0)} working sets</div></div><div class="inline-actions"><button class="icon-btn" aria-label="Move ${esc(day.name)} up" data-action="move-day" data-index="${index}" data-dir="-1" ${index === 0 ? 'disabled' : ''}>↑</button><button class="icon-btn" aria-label="Move ${esc(day.name)} down" data-action="move-day" data-index="${index}" data-dir="1" ${index === program.days.length - 1 ? 'disabled' : ''}>↓</button><button class="icon-btn" aria-label="Edit ${esc(day.name)}" data-action="day-options" data-id="${esc(day.id)}">···</button></div></div>
      ${day.exercises.map((e, i) => {const settings=effectiveExerciseSettings(e);return `<div class="exercise-editor-row"><div class="list-row"><div><div class="row-title">${esc(e.name)}</div><div class="exercise-editor-meta">${e.sets} × ${esc(e.reps)} · ${esc(e.muscle)} · ${settings.rest}s rest · +${settings.increment}${esc(state.preferences.weightUnit)}</div></div><div class="inline-actions"><button class="icon-btn" aria-label="Move ${esc(e.name)} up" data-action="move-exercise" data-day="${esc(day.id)}" data-index="${i}" data-dir="-1" ${i === 0 ? 'disabled' : ''}>↑</button><button class="icon-btn" aria-label="Move ${esc(e.name)} down" data-action="move-exercise" data-day="${esc(day.id)}" data-index="${i}" data-dir="1" ${i === day.exercises.length - 1 ? 'disabled' : ''}>↓</button><button class="icon-btn" aria-label="Edit ${esc(e.name)}" data-action="exercise-edit" data-day="${esc(day.id)}" data-id="${esc(e.id)}">✎</button></div></div></div>`;}).join('')}
      <button class="mini-link" data-action="exercise-add" data-day="${esc(day.id)}">+ Add exercise</button></section>`).join('')}
    <button class="btn btn-ghost btn-full" data-action="day-add">+ Add training day</button>
    <h2 class="section-label">Return to training</h2><div class="panel"><label class="check-row"><input type="checkbox" data-setting="returnEnabled" ${state.preferences.returnEnabled ? 'checked' : ''}> <span>Enable the temporary return session</span></label><div class="field"><label for="return-week">Gradual volume target · Week</label><select class="select" id="return-week" data-setting="returnWeek">${[1,2,3,4].map(n=>`<option value="${n}" ${state.preferences.returnWeek===n?'selected':''}>Week ${n} · ${[50,70,80,100][n-1]}% of normal volume</option>`).join('')}</select></div>${(state.preferences.returnExercises||[]).map((e,i)=>`<div class="list-row"><div><div class="row-title">${esc(e.name)}</div><div class="row-sub">${e.sets} × ${esc(e.reps)}</div></div><div class="inline-actions"><button class="btn btn-small btn-ghost" data-action="return-edit" data-index="${i}">Edit</button><button class="icon-btn" aria-label="Remove ${esc(e.name)} from return session" data-action="return-remove" data-index="${i}">×</button></div></div>`).join('')}<button class="mini-link" data-action="return-add">+ Add return session exercise</button></div>`;
}

function renderHistory() {
  const exercises = allExercises();
  const selected = document.querySelector('#history-exercise')?.value || '';
  const progression = selected ? renderProgression(selected) : '';
  return `<h1 class="page-heading">Training history.</h1><p class="page-sub">Every session keeps the program, targets and results you logged that day.</p>
    <h2 class="section-label">Exercise progression</h2><div class="panel"><div class="field"><label for="history-exercise">EXERCISE</label><select class="select" id="history-exercise"><option value="">Choose an exercise</option>${exercises.map(e=>`<option value="${esc(e.id)}" ${selected===e.id?'selected':''}>${esc(e.name)}</option>`).join('')}</select></div>${progression || '<div class="row-sub">Choose an exercise to see its history across programs.</div>'}</div>
    <h2 class="section-label">Completed sessions · ${state.history.length}</h2>${state.history.length ? state.history.map(workout => `<button class="panel history-row" style="margin-top:10px" data-action="view-history" data-id="${esc(workout.id)}"><div class="list-row"><div><div class="row-title">${esc(workout.dayName)}</div><div class="row-sub">${fmtDate(workout.startedAt, { weekday: 'long', year: 'numeric', month: 'long', day: 'numeric' })} · ${esc(workout.programName)}</div></div><span class="tag">${Math.round((workout.durationMs || 0)/60000)} min</span></div><div class="row-sub">${workout.exercises.filter(e=>!e.skipped).length} exercises · ${workout.exercises.reduce((n,e)=>n+e.sets.filter(s=>s.status==='completed').length,0)} sets logged</div></button>`).join('') : '<div class="panel empty">Completed workouts will appear here.</div>'}`;
}

function renderProgression(id) {
  const matches = state.history.flatMap(w => w.exercises.filter(e => e.exerciseId === id).map(e => ({ w, e }))).slice(0, 12);
  if (!matches.length) return '<div class="row-sub">No completed sets for this exercise yet.</div>';
  const bestSet = matches.flatMap(({ e }) => e.sets.filter(s=>s.status==='completed')).sort((a,b)=>(Number(b.weight)||0)-(Number(a.weight)||0))[0];
  const unit = esc(state.preferences.weightUnit);
  return `<div class="list-row"><div class="row-title">Best recorded set</div><div class="row-title">${bestSet ? `${esc(bestSet.weight||'—')} ${unit} × ${esc(bestSet.reps||'—')}` : 'No completed sets'}</div></div>${matches.map(({w,e})=>`<div class="history-detail"><div class="row-title">${fmtDate(w.startedAt, {month:'short',day:'numeric',year:'numeric'})} · ${esc(w.dayName)}</div><div class="row-sub">${esc(e.targetSets)} × ${esc(e.targetReps)} target · ${avgWeightAndReps(e)||'No sets completed'}</div></div>`).join('')}`;
}

function renderSettings() {
  const p = state.preferences;
  return `<h1 class="page-heading">Settings.</h1><p class="page-sub">Your training data stays in this browser. Back it up before changing devices.</p>
    <h2 class="section-label">Appearance & units</h2><section class="panel"><div class="field"><label for="theme-select">APPEARANCE</label><select class="select" id="theme-select" data-setting="theme"><option value="system" ${p.theme==='system'?'selected':''}>System</option><option value="light" ${p.theme==='light'?'selected':''}>Light</option><option value="dark" ${p.theme==='dark'?'selected':''}>Dark</option></select></div><div class="field"><label for="unit-select">WEIGHT UNIT</label><select class="select" id="unit-select" data-setting="weightUnit"><option value="kg" ${p.weightUnit==='kg'?'selected':''}>Kilograms (kg)</option><option value="lb" ${p.weightUnit==='lb'?'selected':''}>Pounds (lb)</option></select></div><div class="field"><label for="sessions-select">SESSIONS PER WEEK · Planned</label><select class="select" id="sessions-select" data-setting="sessionsPerWeek">${[1,2,3,4,5,6,7].map(n=>`<option value="${n}" ${p.sessionsPerWeek===n?'selected':''}>${n}</option>`).join('')}</select></div></section>
    <h2 class="section-label">Rest timer</h2><section class="panel"><div class="field-grid"><label class="field"><span class="field-label">Compound default · sec</span><input type="number" min="0" max="900" step="15" value="${p.restCompound}" data-setting="restCompound"></label><label class="field"><span class="field-label">Isolation default · sec</span><input type="number" min="0" max="900" step="15" value="${p.restIsolation}" data-setting="restIsolation"></label></div><div class="hint">Global defaults apply to compound and isolation exercises unless an exercise has its own saved rest time. Barbell Bench Press starts at 180 seconds. When a timer ends, REP can sound while open; iOS may suspend audio, vibration and JavaScript while the screen is locked. The saved end time makes the countdown correct when you return. Screen wake lock depends on browser support.</div></section>
    <h2 class="section-label">Backup & restore</h2><section class="panel"><div class="row-sub">Export routines, preferences and workout history as one JSON backup. Browser storage can be removed by clearing Safari data or uninstalling the app, so keep a backup somewhere safe.</div><div class="button-row" style="margin-top:13px"><button class="btn btn-primary btn-small" data-action="export-json">Export full backup</button><button class="btn btn-ghost btn-small" data-action="import-json">Import backup</button><button class="btn btn-ghost btn-small" data-action="export-csv">Export history CSV</button></div></section>
    <h2 class="section-label">Data</h2><section class="panel"><div class="row-sub">No account, server or analytics. Workout information is stored on this device using Safari's local browser storage.</div><button class="btn btn-danger btn-small" style="margin-top:12px" data-action="reset-data">Reset all local data</button></section>`;
}

function openDialog(title, body) {
  dialog.innerHTML = `<form method="dialog" class="dialog-body"><header class="dialog-head"><h2 id="dialog-title">${esc(title)}</h2><button class="close-btn" type="button" data-action="close-dialog" aria-label="Close">×</button></header>${body}</form>`;
  if (!dialog.open) dialog.showModal();
}
function closeDialog() { if (dialog.open) dialog.close(); dialog.innerHTML = ''; render(); }

function formActions(saveText = 'Save', extra = '') {
  return `<div class="dialog-actions">${extra}<button class="btn btn-primary" type="submit">${saveText}</button></div>`;
}

function openProgramForm(program = null) {
  openDialog(program ? 'Rename program' : 'New program', `<label class="field"><span class="field-label">PROGRAM NAME</span><input name="name" maxlength="70" required value="${esc(program?.name || '')}" placeholder="e.g. Upper / Lower"></label><input type="hidden" name="action" value="${program ? 'save-program-name' : 'create-program'}"><input type="hidden" name="id" value="${esc(program?.id || '')}">${formActions(program ? 'Save name' : 'Create program')}`);
}

function openDayForm(day = null) {
  const ids = getProgram().days;
  openDialog(day ? 'Training day' : 'Add training day', `<label class="field"><span class="field-label">DAY NAME</span><input name="name" maxlength="50" required value="${esc(day?.name || '')}" placeholder="e.g. UPPER"></label>${day ? `<input type="hidden" name="action" value="save-day-name"><input type="hidden" name="id" value="${esc(day.id)}">${formActions('Save day', '<button class="btn btn-danger" type="button" data-action="delete-day" data-id="'+esc(day.id)+'">Delete</button>')}` : `<input type="hidden" name="action" value="create-day">${formActions('Add day')}`}`);
}

function exerciseFormFields(exercise = {}) {
  return `<label class="field"><span class="field-label">EXERCISE NAME</span><input name="name" required maxlength="80" value="${esc(exercise.name || '')}" placeholder="e.g. Cable Fly"></label>
    <div class="field-grid"><label class="field"><span class="field-label">WORKING SETS</span><input name="sets" type="number" min="0" max="30" required value="${esc(exercise.sets ?? 3)}"></label><label class="field"><span class="field-label">TARGET REPS</span><input name="reps" required maxlength="20" value="${esc(exercise.reps || '8–12')}" placeholder="8–12"></label></div>
    <div class="field-grid"><label class="field"><span class="field-label">PRIMARY MUSCLE</span><select name="muscle">${muscles.map(m=>`<option value="${esc(m)}" ${exercise.muscle===m?'selected':''}>${esc(m)}</option>`).join('')}</select></label><label class="field"><span class="field-label">REST · SECONDS</span><input name="rest" type="number" min="0" max="900" step="15" required value="${esc(exercise.rest ?? 90)}"></label></div>
    <div class="field-grid"><label class="field"><span class="field-label">WEIGHT INCREMENT · ${esc(state.preferences.weightUnit)}</span><input name="increment" type="number" min="0" max="100" step="0.25" required value="${esc(exercise.increment ?? 2.5)}"></label><label class="field"><span class="field-label">LOAD TYPE</span><select name="loadType"><option value="weighted" ${exercise.loadType==='weighted'?'selected':''}>Weighted</option><option value="bodyweight" ${exercise.loadType==='bodyweight'?'selected':''}>Bodyweight</option><option value="assisted" ${exercise.loadType==='assisted'?'selected':''}>Assisted</option></select></label></div>`;
}

function openExerciseForm(dayId, exercise = null, returnIndex = null) {
  const isReturn = returnIndex !== null;
  const shownExercise = exercise && !isReturn ? { ...exercise, ...effectiveExerciseSettings(exercise) } : exercise;
  openDialog(isReturn ? 'Return session exercise' : exercise ? 'Edit exercise' : 'Add exercise', `${exerciseFormFields(shownExercise || {})}<input type="hidden" name="action" value="${isReturn ? 'save-return-exercise' : exercise ? 'save-exercise' : 'create-exercise'}"><input type="hidden" name="dayId" value="${esc(dayId || '')}"><input type="hidden" name="id" value="${esc(exercise?.id || '')}"><input type="hidden" name="returnIndex" value="${returnIndex ?? ''}">${formActions(exercise ? 'Save exercise' : 'Add exercise', exercise && !isReturn ? '<button class="btn btn-danger" type="button" data-action="delete-exercise" data-day="'+esc(dayId)+'" data-id="'+esc(exercise.id)+'">Remove</button>' : '')}`);
}

function openDayChoice() {
  const program = getProgram();
  openDialog('Choose a workout', `<div>${program.days.map(day=>`<button type="button" class="list-row history-row" style="width:100%;background:transparent;color:var(--text)" data-action="start-day" data-day="${esc(day.id)}"><div><div class="row-title">${esc(day.name)}</div><div class="row-sub">${day.exercises.length} exercises · ${day.exercises.reduce((n,e)=>n+e.sets,0)} sets</div></div><span aria-hidden="true">→</span></button>`).join('')}</div>`);
}

function openExerciseOptions(index) {
  const e = state.activeWorkout?.exercises[index];
  if (!e) return;
  openDialog(e.name, `<button class="list-row history-row" style="width:100%;background:transparent;color:var(--text)" data-action="skip-exercise" data-index="${index}"><div><div class="row-title">${e.skipped ? 'Restore exercise' : 'Skip exercise'}</div><div class="row-sub">Temporary for this session only</div></div></button><button class="list-row history-row" style="width:100%;background:transparent;color:var(--text)" data-action="replace-exercise" data-index="${index}"><div><div class="row-title">Replace exercise</div><div class="row-sub">Choose an exercise for this workout only</div></div></button><div class="field-grid"><label class="field"><span class="field-label">SESSION SETS</span><input type="number" min="0" max="30" value="${e.targetSets}" data-session-target="sets" data-index="${index}"></label><label class="field"><span class="field-label">SESSION REPS</span><input value="${esc(e.targetReps)}" data-session-target="reps" data-index="${index}"></label></div><label class="field"><span class="field-label">EXERCISE NOTES</span><textarea data-workout-ex-note="${index}" placeholder="Optional notes">${esc(e.notes)}</textarea></label>`);
}

function openSetOptions(index, setIndex) {
  const set=state.activeWorkout?.exercises[index]?.sets[setIndex];
  if(!set)return;
  openDialog(set.warmup?'Warm-up set':`Set ${setIndex+1}`,`<div class="button-row" style="margin-top:16px"><button class="btn ${set.status==='pending'?'btn-primary':'btn-ghost'}" type="button" data-action="set-status" data-index="${index}" data-set="${setIndex}" data-status="pending">Pending</button><button class="btn ${set.status==='completed'?'btn-primary':'btn-ghost'}" type="button" data-action="set-status" data-index="${index}" data-set="${setIndex}" data-status="completed">Completed</button><button class="btn ${set.status==='failed'?'btn-primary':'btn-ghost'}" type="button" data-action="set-status" data-index="${index}" data-set="${setIndex}" data-status="failed">Failed</button><button class="btn ${set.status==='skipped'?'btn-primary':'btn-ghost'}" type="button" data-action="set-status" data-index="${index}" data-set="${setIndex}" data-status="skipped">Skipped</button></div><div class="dialog-actions"><button class="btn btn-danger" type="button" data-action="remove-specific-set" data-index="${index}" data-set="${setIndex}">Remove set</button></div>`);
}

function openHistory(workout) {
  if (!workout) return;
  const details = workout.exercises.map((e, i) => `<div class="history-detail"><div class="row-title">${esc(e.name)}${e.skipped ? ' · skipped' : ''}</div><div class="row-sub">Target ${esc(e.targetSets)} × ${esc(e.targetReps)}</div>${e.sets.map((s,j)=>`<div class="row-sub">${s.warmup?'Warm-up':`Set ${j+1}`} · ${esc(s.weight||'—')} ${esc(state.preferences.weightUnit)} × ${esc(s.reps||'—')} · ${esc(s.status)}${s.rir!==''&&s.rir!==undefined?` · ${esc(s.rir)} RIR`:''}</div>`).join('')}<button class="mini-link" type="button" data-action="edit-history-exercise" data-workout="${esc(workout.id)}" data-index="${i}">Correct sets</button></div>`).join('');
  openDialog(esc(workout.dayName), `<div class="row-sub">${fmtDate(workout.startedAt, {weekday:'long',year:'numeric',month:'long',day:'numeric'})} · ${esc(workout.programName)} · ${Math.round((workout.durationMs||0)/60000)} min</div>${details}<label class="field"><span class="field-label">SESSION NOTES</span><textarea data-history-note="${esc(workout.id)}">${esc(workout.notes||'')}</textarea></label><div class="dialog-actions"><button type="button" class="btn btn-danger" data-action="delete-history" data-id="${esc(workout.id)}">Delete workout</button><button type="button" class="btn btn-ghost" data-action="close-dialog">Done</button></div>`);
}

function startTimer(workout, exercise, set, setIndex) {
  const rest = Number(exercise.rest) || 0;
  if (!rest) { workout.timer = null; return; }
  workout.timer = { exerciseName: exercise.name, setNumber: exercise.sets.slice(0, setIndex + 1).filter(s=>!s.warmup).length, duration: rest, endAt: Date.now() + rest * 1000, paused: false, remainingMs: 0, notified: false };
  requestWakeLock();
}

function convertWeights(data, from, to) {
  const factor = from === 'kg' ? 2.20462262 : 1 / 2.20462262;
  const convert = value => value === '' || value === null || value === undefined || !Number.isFinite(Number(value)) ? value : String(Math.round(Number(value) * factor * 100) / 100);
  for (const program of data.programs) for (const day of program.days) for (const exercise of day.exercises) exercise.increment = Math.round(Number(exercise.increment || 0) * factor * 100) / 100;
  for (const exercise of data.preferences.returnExercises || []) exercise.increment = Math.round(Number(exercise.increment || 0) * factor * 100) / 100;
  for (const setting of Object.values(data.preferences.exerciseSettings || {})) if (setting.increment !== undefined) setting.increment = Math.round(Number(setting.increment) * factor * 100) / 100;
  for (const workout of [...data.history, ...(data.activeWorkout ? [data.activeWorkout] : [])]) for (const exercise of workout.exercises) { exercise.increment = Math.round(Number(exercise.increment || 0) * factor * 100) / 100; for (const set of exercise.sets) set.weight = convert(set.weight); }
  data.preferences.weightUnit = to;
}

function requestWakeLock() {
  if (!('wakeLock' in navigator) || wakeLockRequested) return;
  wakeLockRequested = true;
  navigator.wakeLock.request('screen').then(lock => { wakeLock = lock; lock.addEventListener('release', () => { wakeLock = null; }); }).catch(() => { wakeLockRequested = false; });
}
function releaseWakeLock() {
  if (wakeLock) wakeLock.release().catch(() => {});
  wakeLock = null; wakeLockRequested = false;
}

function tickTimer() {
  const timer = state.activeWorkout?.timer;
  if (!timer) return;
  const remaining = getTimerRemaining(timer);
  const dock = document.querySelector('.timer-dock');
  const time = dock?.querySelector('.timer-time');
  const label = dock?.querySelector('.timer-label');
  if (time) time.textContent = remaining <= 0 ? 'Ready' : clock(remaining);
  if (label && remaining <= 0) label.textContent = 'REST COMPLETE';
  if (remaining <= 0) {
    dock?.classList.add('done');
    if (!timer.notified && lastNotifiedTimer !== timer.endAt) {
      lastNotifiedTimer = timer.endAt;
      state.activeWorkout.timer.notified = true;
      save();
      alertUser();
    }
  }
}

function alertUser() {
  try {
    const context = new (window.AudioContext || window.webkitAudioContext)();
    const oscillator = context.createOscillator();
    const gain = context.createGain();
    oscillator.connect(gain); gain.connect(context.destination);
    oscillator.frequency.value = 880;
    gain.gain.setValueAtTime(.001, context.currentTime);
    gain.gain.exponentialRampToValueAtTime(.15, context.currentTime + .03);
    gain.gain.exponentialRampToValueAtTime(.001, context.currentTime + .5);
    oscillator.start(); oscillator.stop(context.currentTime + .55);
    oscillator.onended = () => context.close();
  } catch { /* Audio may be unavailable or suspended on iOS. */ }
  if (navigator.vibrate) navigator.vibrate([180, 80, 180]);
}

function beginWorkout(dayId, isReturn = false) {
  if (state.activeWorkout) { page = 'workout'; closeDialog(); render(); return; }
  const program = getProgram();
  const day = program.days.find(d=>d.id===dayId) || program.days[0];
  if (!day) return;
  const source = isReturn ? (state.preferences.returnExercises || returnSession()) : day.exercises;
  const workout = createWorkout(program, day, isReturn, source);
  for (const exercise of workout.exercises) {
    const prior = previousFor(exercise.exerciseId)?.exercise;
    const firstWeight = prior?.sets.find(s=>!s.warmup && s.status==='completed')?.weight;
    if (firstWeight !== undefined) for (const set of exercise.sets) set.weight = firstWeight;
    const settings = state.preferences.exerciseSettings[exercise.exerciseId];
    if (settings?.increment !== undefined) exercise.increment = settings.increment;
    if (!isReturn) {
      if (settings?.rest !== undefined) exercise.rest = settings.rest;
      else if (exercise.exerciseId === 'barbell-bench-press') exercise.rest = 180;
      else exercise.rest = exercise.kind === 'compound' ? Number(state.preferences.restCompound) : Number(state.preferences.restIsolation);
    }
  }
  update(s=>{ s.activeWorkout = workout; }, false);
  page = 'workout'; closeDialog(); render();
}

function completeWorkout() {
  const workout = state.activeWorkout;
  if (!workout) return;
  const done = workout.exercises.reduce((n,e)=>n+e.sets.filter(s=>!s.warmup&&s.status==='completed').length,0);
  if (!done && !confirm('No working sets are marked complete. Save this partial workout anyway?')) return;
  const finished = { ...structuredClone(workout), completedAt: Date.now(), durationMs: Date.now()-workout.startedAt };
  update(s=>{ s.history.unshift(finished); s.activeWorkout = null; });
  releaseWakeLock();
  page = 'workout';
}

function setStatus(index, setIndex, status, toggle = true) {
  update(s=>{
    const w = s.activeWorkout; const ex = w?.exercises[index]; const set = ex?.sets[setIndex];
    if (!set) return;
    const next = toggle && set.status === 'completed' && status === 'completed' ? 'pending' : status;
    set.status = next;
    if (next === 'completed' && !set.warmup) startTimer(w, ex, set, setIndex);
    else if (w.timer?.setNumber === ex.sets.slice(0,setIndex+1).filter(x=>!x.warmup).length && w.timer.exerciseName === ex.name) w.timer = null;
  });
}

function openReplace(index) {
  const ex = state.activeWorkout?.exercises[index];
  if (!ex) return;
  const options = allExercises().filter(e=>e.id !== ex.exerciseId);
  openDialog('Replace exercise', `<div class="field"><label for="replace-select">CHOOSE EXERCISE</label><select id="replace-select" class="select">${options.map(e=>`<option value="${esc(e.id)}">${esc(e.name)}</option>`).join('')}</select></div><div class="dialog-actions"><button class="btn btn-ghost" type="button" data-action="close-dialog">Cancel</button><button class="btn btn-primary" type="button" data-action="replace-confirm" data-index="${index}">Replace</button></div>`);
}

function exportJson() {
  const blob = new Blob([JSON.stringify(state, null, 2)], { type: 'application/json' });
  download(blob, `rep-backup-${new Date().toISOString().slice(0,10)}.json`);
}
function download(blob, name) {
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a'); a.href = url; a.download = name; a.click();
  setTimeout(()=>URL.revokeObjectURL(url), 1000);
}
function exportCsv() {
  const rows = [['date','program','day','exercise','set','type','weight','unit','reps','status','rir','notes']];
  for (const w of state.history) for (const e of w.exercises) for (const [i,s] of e.sets.entries()) rows.push([new Date(w.startedAt).toISOString(),w.programName,w.dayName,e.name,i+1,s.warmup?'warmup':'working',s.weight,state.preferences.weightUnit,s.reps,s.status,s.rir??'',e.notes||w.notes||'']);
  const cell=value=>{const text=String(value);const safe=/^[=+\-@\t\r]/.test(text)?`'${text}`:text;return `"${safe.replaceAll('"','""')}"`;};
  download(new Blob([rows.map(r=>r.map(cell).join(',')).join('\r\n')], {type:'text/csv'}), `rep-history-${new Date().toISOString().slice(0,10)}.csv`);
}

function formObject(form) { return Object.fromEntries(new FormData(form).entries()); }

app.addEventListener('click', event => {
  const button = event.target.closest('[data-action]');
  if (!button) return;
  const { action } = button.dataset;
  if (action === 'navigate') { page = button.dataset.page; render(); return; }
  if (action === 'close-dialog') { closeDialog(); return; }
  if (action === 'choose-workout') { openDayChoice(); return; }
  if (action === 'start-day') { beginWorkout(button.dataset.day); return; }
  if (action === 'start-return') { beginWorkout(getProgram().days[0]?.id, true); return; }
  if (action === 'finish-workout') { completeWorkout(); return; }
  if (action === 'complete-set') { setStatus(Number(button.dataset.index),Number(button.dataset.set), 'completed'); return; }
  if (action === 'add-set' || action === 'add-warmup') {
    update(s=>{ const e=s.activeWorkout?.exercises[Number(button.dataset.index)]; if (!e) return; const warmup=action==='add-warmup'; const prior=[...e.sets].reverse().find(set=>!set.warmup&&set.weight!=='')?.weight ?? previousFor(e.exerciseId)?.exercise?.sets.find(set=>!set.warmup&&set.status==='completed')?.weight ?? ''; e.sets.push({id:crypto.randomUUID(),weight:prior,reps:'',rir:'',status:'pending',warmup}); if (!warmup) e.targetSets=Number(e.targetSets)+1; }); return;
  }
  if (action === 'remove-set') {const i=Number(button.dataset.index);update(s=>{const e=s.activeWorkout?.exercises[i];const at=e?.sets.findLastIndex(set=>!set.warmup);if(at>=0){e.sets.splice(at,1);e.targetSets=Math.max(0,Number(e.targetSets)-1);}});return;}
  if (action === 'toggle-rir') {const i=Number(button.dataset.index);update(s=>{const e=s.activeWorkout?.exercises[i];if(e){e.rirEnabled=!e.rirEnabled;if(e.rirEnabled)for(const set of e.sets)if(!set.warmup&&set.rir===undefined)set.rir='';}});return;}
  if (action === 'exercise-options') { openExerciseOptions(Number(button.dataset.index)); return; }
  if (action === 'set-options') {openSetOptions(Number(button.dataset.index),Number(button.dataset.set));return;}
  if (action === 'set-status') {setStatus(Number(button.dataset.index),Number(button.dataset.set),button.dataset.status,false);closeDialog();return;}
  if (action === 'remove-specific-set') {const i=Number(button.dataset.index),j=Number(button.dataset.set);update(s=>{const e=s.activeWorkout.exercises[i],set=e.sets[j];e.sets.splice(j,1);if(set&&!set.warmup)e.targetSets=Math.max(0,Number(e.targetSets)-1);});closeDialog();return;}
  if (action === 'skip-exercise') { const i=Number(button.dataset.index); update(s=>{s.activeWorkout.exercises[i].skipped=!s.activeWorkout.exercises[i].skipped;}); closeDialog(); return; }
  if (action === 'replace-exercise') { openReplace(Number(button.dataset.index)); return; }
  if (action === 'replace-confirm') { const choice=document.querySelector('#replace-select')?.value; const replacement=allExercises().find(e=>e.id===choice); const i=Number(button.dataset.index); if(replacement) update(s=>{const old=s.activeWorkout.exercises[i]; s.activeWorkout.exercises[i]={...old,exerciseId:replacement.id,name:replacement.name,muscle:replacement.muscle,targetSets:replacement.sets,targetReps:replacement.reps,rest:replacement.rest,increment:replacement.increment,sets:Array.from({length:replacement.sets},()=>({id:crypto.randomUUID(),weight:'',reps:'',rir:'',status:'pending',warmup:false}))};}); closeDialog(); return; }
  if (action === 'apply-progression') { const i=Number(button.dataset.index); const weight=button.dataset.weight; update(s=>{const e=s.activeWorkout.exercises[i]; for(const set of e.sets) if(!set.warmup) set.weight=weight;}); return; }
  if (action.startsWith('timer-')) {
    update(s=>{const t=s.activeWorkout?.timer;if(!t)return;const now=Date.now();
      if(action==='timer-adjust'){const change=Number(button.dataset.seconds)*1000; const remain=getTimerRemaining(t); if(t.paused)t.remainingMs=Math.max(0,remain+change);else t.endAt=Math.max(now,t.endAt+change); t.notified=false;}
      if(action==='timer-pause'){if(t.paused){t.endAt=now+t.remainingMs;t.paused=false;t.notified=false;requestWakeLock();}else{t.remainingMs=getTimerRemaining(t);t.paused=true;releaseWakeLock();}}
      if(action==='timer-skip'){s.activeWorkout.timer=null;releaseWakeLock();}
      if(action==='timer-restart'){t.paused=false;t.remainingMs=0;t.endAt=now+t.duration*1000;t.notified=false;lastNotifiedTimer='';requestWakeLock();}
    }); return;
  }
  if (action === 'program-create') { openProgramForm(); return; }
  if (action === 'program-rename') { openProgramForm(getProgram()); return; }
  if (action === 'program-duplicate') { const p=structuredClone(getProgram()); p.id=crypto.randomUUID(); p.name=`${p.name} copy`; p.days=p.days.map(d=>({...d,id:crypto.randomUUID()})); update(s=>{s.programs.push(p);s.activeProgramId=p.id;}); return; }
  if (action === 'program-delete') { if(state.programs.length<2)return; if(confirm(`Delete “${getProgram().name}”? Completed workouts will remain in history.`)) update(s=>{s.programs=s.programs.filter(p=>p.id!==s.activeProgramId);s.activeProgramId=s.programs[0].id;}); return; }
  if (action === 'day-add') { openDayForm(); return; }
  if (action === 'day-options') { openDayForm(getProgram().days.find(d=>d.id===button.dataset.id)); return; }
  if (action === 'delete-day') { const id=button.dataset.id; if(confirm('Delete this training day? Completed workouts will remain in history.')){update(s=>{s.programs.find(p=>p.id===s.activeProgramId).days=s.programs.find(p=>p.id===s.activeProgramId).days.filter(d=>d.id!==id);});closeDialog();} return; }
  if (action === 'move-day') { const i=Number(button.dataset.index), j=i+Number(button.dataset.dir); update(s=>{const a=s.programs.find(p=>p.id===s.activeProgramId).days;[a[i],a[j]]=[a[j],a[i]];});return; }
  if (action === 'exercise-add') { openExerciseForm(button.dataset.day); return; }
  if (action === 'exercise-edit') { const d=getProgram().days.find(x=>x.id===button.dataset.day); openExerciseForm(d.id,d.exercises.find(e=>e.id===button.dataset.id)); return; }
  if (action === 'move-exercise') {const di=getProgram().days.findIndex(d=>d.id===button.dataset.day);const i=Number(button.dataset.index),j=i+Number(button.dataset.dir);update(s=>{const a=s.programs.find(p=>p.id===s.activeProgramId).days[di].exercises;[a[i],a[j]]=[a[j],a[i]];});return;}
  if (action === 'delete-exercise') {const d=button.dataset.day,id=button.dataset.id;if(confirm('Remove this exercise from the program? Its workout history will stay.')){update(s=>{const day=s.programs.find(p=>p.id===s.activeProgramId).days.find(x=>x.id===d);day.exercises=day.exercises.filter(e=>e.id!==id);});closeDialog();}return;}
  if (action === 'return-edit') { openExerciseForm('',state.preferences.returnExercises[Number(button.dataset.index)],Number(button.dataset.index));return; }
  if (action === 'return-add') { openExerciseForm('',null,-1);return; }
  if (action === 'return-remove') {const i=Number(button.dataset.index);update(s=>{s.preferences.returnExercises.splice(i,1);});return;}
  if (action === 'view-history') {openHistory(state.history.find(w=>w.id===button.dataset.id));return;}
  if (action === 'delete-history') {if(confirm('Delete this completed workout? This cannot be undone.')){update(s=>{s.history=s.history.filter(w=>w.id!==button.dataset.id);});closeDialog();}return;}
  if (action === 'edit-history-exercise') {const w=state.history.find(x=>x.id===button.dataset.workout);const i=Number(button.dataset.index);const e=w?.exercises[i];if(!e)return;openDialog(`Correct ${e.name}`,`<div>${e.sets.map((set,si)=>`<div class="field-grid"><label class="field"><span class="field-label">SET ${si+1} · WEIGHT</span><input type="number" step="0.5" data-history-set="weight" data-workout="${esc(w.id)}" data-ex="${i}" data-set="${si}" value="${esc(set.weight)}"></label><label class="field"><span class="field-label">REPS</span><input type="number" data-history-set="reps" data-workout="${esc(w.id)}" data-ex="${i}" data-set="${si}" value="${esc(set.reps)}"></label></div><select class="select" data-history-status="" data-workout="${esc(w.id)}" data-ex="${i}" data-set="${si}">${['pending','completed','failed','skipped'].map(x=>`<option ${set.status===x?'selected':''}>${x}</option>`).join('')}</select>`).join('')}</div><div class="dialog-actions"><button type="button" class="btn btn-primary" data-action="close-dialog">Done</button></div>`);return;}
  if (action === 'export-json') {exportJson();return;}
  if (action === 'export-csv') {exportCsv();return;}
  if (action === 'import-json') {importFile.click();return;}
  if (action === 'reset-data') {if(confirm('Permanently delete all programs, preferences and workout history from this browser? Export a backup first if needed.')){storageLocked=false;state=makeInitialState();save();page='workout';render();}return;}
});

app.addEventListener('change', event => {
  const target=event.target;
  if(target.id==='program-select'){update(s=>{s.activeProgramId=target.value;});return;}
  if(target.id==='history-exercise'){render();return;}
  const key=target.dataset.setting;
  if(key){const value=target.type==='checkbox'?target.checked:target.type==='number'||['sessionsPerWeek','returnWeek','restCompound','restIsolation'].includes(key)?Number(target.value):target.value;update(s=>{if(key==='weightUnit'&&s.preferences.weightUnit!==value)convertWeights(s,s.preferences.weightUnit,value);else s.preferences[key]=value;});return;}
});

app.addEventListener('input', event => {
  const t=event.target;
  if(t.dataset.setField){
    const ex=state.activeWorkout?.exercises[Number(t.dataset.ex)], set=ex?.sets[Number(t.dataset.set)];
    if(set){set[t.dataset.setField]=t.value;save();}
  }
  if(t.dataset.note==='workout'){state.activeWorkout.notes=t.value;save();}
  if(t.dataset.workoutExNote!==undefined){state.activeWorkout.exercises[Number(t.dataset.workoutExNote)].notes=t.value;save();}
  if(t.dataset.historyNote){const w=state.history.find(x=>x.id===t.dataset.historyNote);if(w){w.notes=t.value;save();}}
  if(t.dataset.historySet){const w=state.history.find(x=>x.id===t.dataset.workout),set=w?.exercises[Number(t.dataset.ex)]?.sets[Number(t.dataset.set)];if(set){set[t.dataset.historySet]=t.value;save();}}
  if(t.dataset.historyStatus!==undefined){const w=state.history.find(x=>x.id===t.dataset.workout),set=w?.exercises[Number(t.dataset.ex)]?.sets[Number(t.dataset.set)];if(set){set.status=t.value;save();}}
});

dialog.addEventListener('submit', event => {
  event.preventDefault();
  const values=formObject(event.target);
  const action=values.action;
  if(action==='create-program'){
    const p={id:crypto.randomUUID(),name:values.name.trim(),days:[]};update(s=>{s.programs.push(p);s.activeProgramId=p.id;});page='program';closeDialog();render();return;
  }
  if(action==='save-program-name'){update(s=>{const p=s.programs.find(x=>x.id===values.id);if(p)p.name=values.name.trim();});closeDialog();return;}
  if(action==='create-day'){update(s=>{const p=s.programs.find(x=>x.id===s.activeProgramId);p.days.push({id:crypto.randomUUID(),name:values.name.trim(),exercises:[]});});closeDialog();return;}
  if(action==='save-day-name'){update(s=>{const d=s.programs.find(x=>x.id===s.activeProgramId).days.find(x=>x.id===values.id);if(d)d.name=values.name.trim();});closeDialog();return;}
  const buildExercise=()=>({id:values.id||crypto.randomUUID(),name:values.name.trim(),sets:Number(values.sets),reps:values.reps.trim(),muscle:values.muscle,rest:Number(values.rest),increment:Number(values.increment),loadType:values.loadType||'weighted',kind:Number(values.rest)>=150?'compound':'isolation'});
  if(action==='create-exercise'){const ex=buildExercise();update(s=>{s.programs.find(p=>p.id===s.activeProgramId).days.find(d=>d.id===values.dayId).exercises.push(ex);});closeDialog();return;}
  if(action==='save-exercise'){const ex=buildExercise();update(s=>{const d=s.programs.find(p=>p.id===s.activeProgramId).days.find(d=>d.id===values.dayId),i=d.exercises.findIndex(e=>e.id===values.id);if(i>=0)d.exercises[i]=ex; s.preferences.exerciseSettings[ex.id]={rest:ex.rest,increment:ex.increment};});closeDialog();return;}
  if(action==='save-return-exercise'){const ex=buildExercise(),i=Number(values.returnIndex);update(s=>{if(i<0)s.preferences.returnExercises.push(ex);else s.preferences.returnExercises[i]=ex;});closeDialog();return;}
});

dialog.addEventListener('input',event=>{const t=event.target;if(t.dataset.workoutExNote!==undefined){state.activeWorkout.exercises[Number(t.dataset.workoutExNote)].notes=t.value;save();}});

dialog.addEventListener('input',event=>{
  const t=event.target;if(!t.dataset.sessionTarget)return;
  const exercise=state.activeWorkout?.exercises[Number(t.dataset.index)];if(!exercise)return;
  if(t.dataset.sessionTarget==='reps')exercise.targetReps=t.value;
  else {const count=Math.max(0,Math.min(30,Number(t.value)||0));exercise.targetSets=count;const working=exercise.sets.filter(s=>!s.warmup);while(working.length>count){const set=working.pop();exercise.sets.splice(exercise.sets.indexOf(set),1);}while(working.length<count){const set={id:crypto.randomUUID(),weight:'',reps:'',rir:'',status:'pending',warmup:false};exercise.sets.push(set);working.push(set);}}
  save();
});

importFile.addEventListener('change',async()=>{
  const file=importFile.files?.[0];if(!file)return;
  try{const imported=JSON.parse(await file.text());if(!validateBackup(imported)||!imported.programs.some(p=>p.id===imported.activeProgramId))throw new Error('The backup structure or active program is invalid.');
    if(confirm(`Replace current REP data with this backup? It contains ${imported.programs.length} programs and ${imported.history.length} workouts.`)){storageLocked=false;state=normalizeState(imported);save();page='workout';render();}
  }catch(error){alert(`REP could not import this backup. Your current data is unchanged.\n\n${error.message}`);}
  importFile.value='';
});

document.addEventListener('visibilitychange',()=>{
  if(document.visibilityState==='visible'){
    if(state.activeWorkout?.timer&&!state.activeWorkout.timer.paused)requestWakeLock();
    tickTimer();render();
  }else releaseWakeLock();
});
matchMedia('(prefers-color-scheme: dark)').addEventListener?.('change',()=>{if(state.preferences.theme==='system')setTheme();});

render();
if('serviceWorker' in navigator) navigator.serviceWorker.register('/sw.js').catch(error=>console.error('REP offline installation is unavailable.',error));
