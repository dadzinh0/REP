export const STORE_KEY = 'rep.data.v1';
export const muscles = ['Chest', 'Back', 'Shoulders', 'Biceps', 'Triceps', 'Forearms', 'Quads', 'Hamstrings', 'Glutes', 'Calves', 'Core'];

const ex = (name, sets, reps, muscle, rest, kind = 'isolation', increment = 2.5) => ({
  id: name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/(^-|-$)/g, ''),
  name, sets, reps, muscle, rest, kind, increment,
});

export function defaultProgram() {
  return {
    id: 'program-v3', name: 'V3 — Strength & Hypertrophy', days: [
      { id: 'push', name: 'PUSH', exercises: [
        ex('Barbell Bench Press', 3, '4–6', 'Chest', 180, 'compound', 2.5),
        ex('Incline DB Press', 2, '8–10', 'Chest', 150, 'compound', 2),
        ex('DB Lateral Raise', 3, '10–15', 'Shoulders', 90),
        ex('Pec Deck', 2, '12–15', 'Chest', 90),
        ex('Overhead Triceps Extension', 2, '10–15', 'Triceps', 90),
        ex('Cable Triceps Pushdown', 2, '10–15', 'Triceps', 90),
      ] },
      { id: 'pull', name: 'PULL', exercises: [
        ex('Lat Pulldown', 3, '8–12', 'Back', 150, 'compound'),
        ex('Chest-Supported Row', 2, '8–12', 'Back', 150, 'compound'),
        ex('Reverse Pec Deck', 2, '12–20', 'Shoulders', 90),
        ex('EZ-Bar Curl', 2, '8–12', 'Biceps', 90),
        ex('Hammer Curl', 2, '10–15', 'Biceps', 90),
        ex('Wrist Curl', 2, '10–15', 'Forearms', 90),
      ] },
      { id: 'legs', name: 'LEGS', exercises: [
        ex('Smith Machine Squat', 3, '8–12', 'Quads', 150, 'compound'),
        ex('Romanian Deadlift', 3, '8–10', 'Hamstrings', 150, 'compound'),
        ex('Leg Extension', 2, '15–20', 'Quads', 90),
        ex('Leg Curl', 2, '10–15', 'Hamstrings', 90),
        ex('Hyperextension', 2, '6–10', 'Glutes', 90, 'compound'),
        ex('Seated Calf Raise', 3, '10–15', 'Calves', 90),
      ] },
      { id: 'upper', name: 'UPPER HYBRID', exercises: [
        ex('DB Military Press', 2, '6–10', 'Shoulders', 150, 'compound'),
        ex('Dips', 2, '8–12', 'Chest', 150, 'compound', 2.5),
        ex('Neutral-Grip Row', 2, '10–15', 'Back', 150, 'compound'),
        ex('Machine Lateral Raise', 2, '10–15', 'Shoulders', 90),
        ex('Overhead Triceps Extension', 2, '10–15', 'Triceps', 90),
        ex('Incline DB Curl', 2, '10–15', 'Biceps', 90),
      ] },
    ],
  };
}

export function returnSession() {
  const base = defaultProgram().days[0];
  const sets = [2, 1, 2, 1, 1, 1];
  const reps = ['8', '10', '12', '12', '12', '12'];
  return structuredClone(base).exercises.map((exercise, i) => ({ ...exercise, sets: sets[i], reps: reps[i] }));
}

export function makeInitialState() {
  return {
    version: 1, programs: [defaultProgram()], activeProgramId: 'program-v3', activeWorkout: null, history: [],
    preferences: { theme: 'system', restCompound: 150, restIsolation: 90, weightUnit: 'kg', sessionsPerWeek: 4,
      returnEnabled: true, returnWeek: 1, returnExercises: returnSession(), exerciseSettings: {} },
  };
}

export function validateBackup(value) {
  const exercise = e => e && typeof e.id === 'string' && typeof e.name === 'string' && Number.isFinite(e.sets) && e.sets >= 0 && e.sets <= 30 && typeof e.reps === 'string';
  const workoutExercise = e => exercise({ ...e, id: e?.exerciseId, sets: e?.targetSets, reps: e?.targetReps }) && Array.isArray(e.sets) && e.sets.every(s => s && ['pending','completed','failed','skipped'].includes(s.status) && (s.weight === undefined || s.weight === '' || Number.isFinite(Number(s.weight))) && (s.reps === undefined || s.reps === '' || Number.isFinite(Number(s.reps))));
  const workout = w => w && typeof w.id === 'string' && Number.isFinite(w.startedAt) && Array.isArray(w.exercises) && w.exercises.every(workoutExercise);
  return Boolean(value && value.version === 1 && Array.isArray(value.programs) && value.programs.length &&
    Array.isArray(value.history) && value.history.every(workout) && (value.activeWorkout == null || workout(value.activeWorkout)) &&
    value.preferences && typeof value.preferences === 'object' &&
    value.programs.every(p => typeof p.id === 'string' && typeof p.name === 'string' && Array.isArray(p.days) &&
      p.days.every(d => typeof d.id === 'string' && typeof d.name === 'string' && Array.isArray(d.exercises) && d.exercises.every(exercise))) &&
    (!value.preferences.returnExercises || (Array.isArray(value.preferences.returnExercises) && value.preferences.returnExercises.every(exercise))) &&
    (!value.preferences.exerciseSettings || typeof value.preferences.exerciseSettings === 'object'));
}

export function createWorkout(program, day, returnMode = false, returnExercises = null) {
  const source = returnMode ? returnExercises || [] : day.exercises;
  return {
    id: crypto.randomUUID(), startedAt: Date.now(), programId: program.id, programName: program.name,
    dayId: day.id, dayName: returnMode ? 'RETURN SESSION — PUSH' : day.name, returnMode,
    exercises: source.map(e => ({
      exerciseId: e.id, name: e.name, muscle: e.muscle, targetSets: e.sets, targetReps: e.reps,
      rest: e.rest, increment: e.increment, skipped: false, notes: '', rirEnabled: false,
      sets: Array.from({ length: e.sets }, () => ({ id: crypto.randomUUID(), weight: '', reps: '', status: 'pending', warmup: false })),
    })),
    notes: '', timer: null,
  };
}

export function parseRepRange(value) {
  const numbers = String(value).match(/\d+/g)?.map(Number) || [];
  return { low: numbers[0] || 0, high: numbers.at(-1) || numbers[0] || 0 };
}

export function progressionSuggestion(exerciseId, history, reps, increment) {
  const latest = history.find(w => w.exercises.some(e => e.exerciseId === exerciseId));
  const prior = latest?.exercises.find(e => e.exerciseId === exerciseId);
  if (!prior) return null;
  const range = parseRepRange(reps);
  const working = prior.sets.filter(s => !s.warmup && s.status === 'completed');
  if (working.length < (prior.targetSets || 0) || !working.length) return null;
  if (!working.every(s => Number(s.reps) >= range.high)) return null;
  const weight = Math.max(...working.map(s => Number(s.weight) || 0));
  return { weight: +(weight + Number(increment || 2.5)).toFixed(2), previousWeight: weight };
}

export function weekVolume(program) {
  const byMuscle = Object.fromEntries(muscles.map(m => [m, 0]));
  let slots = 0; let sets = 0;
  for (const day of program.days) for (const exercise of day.exercises) {
    slots += 1; sets += Number(exercise.sets) || 0;
    if (byMuscle[exercise.muscle] !== undefined) byMuscle[exercise.muscle] += Number(exercise.sets) || 0;
  }
  return { days: program.days.length, slots, sets, byMuscle };
}

export function totalSets(program) {
  return program.days.reduce((n, day) => n + day.exercises.reduce((m, e) => m + Number(e.sets || 0), 0), 0);
}
