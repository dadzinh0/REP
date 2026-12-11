import test from 'node:test';
import assert from 'node:assert/strict';
import { defaultProgram, returnSession, weekVolume, createWorkout, makeInitialState, validateBackup, progressionSuggestion } from './core.js';

test('default program matches the prescribed 4 days, 24 slots and 54 sets', () => {
  const program = defaultProgram();
  const volume = weekVolume(program);
  assert.equal(program.days.length, 4);
  assert.deepEqual(program.days.map(day => day.exercises.length), [6, 6, 6, 6]);
  assert.equal(volume.slots, 24);
  assert.equal(volume.sets, 54);
  assert.deepEqual(program.days[0].exercises[0], {
    id: 'barbell-bench-press', name: 'Barbell Bench Press', sets: 3, reps: '4–6', muscle: 'Chest', rest: 180, kind: 'compound', increment: 2.5,
  });
  assert.deepEqual(program.days.map(day => [day.name, day.exercises.map(e => [e.name, e.sets, e.reps])]), [
    ['PUSH', [['Barbell Bench Press',3,'4–6'],['Incline DB Press',2,'8–10'],['DB Lateral Raise',3,'10–15'],['Pec Deck',2,'12–15'],['Overhead Triceps Extension',2,'10–15'],['Cable Triceps Pushdown',2,'10–15']]],
    ['PULL', [['Lat Pulldown',3,'8–12'],['Chest-Supported Row',2,'8–12'],['Reverse Pec Deck',2,'12–20'],['EZ-Bar Curl',2,'8–12'],['Hammer Curl',2,'10–15'],['Wrist Curl',2,'10–15']]],
    ['LEGS', [['Smith Machine Squat',3,'8–12'],['Romanian Deadlift',3,'8–10'],['Leg Extension',2,'15–20'],['Leg Curl',2,'10–15'],['Hyperextension',2,'6–10'],['Seated Calf Raise',3,'10–15']]],
    ['UPPER HYBRID', [['DB Military Press',2,'6–10'],['Dips',2,'8–12'],['Neutral-Grip Row',2,'10–15'],['Machine Lateral Raise',2,'10–15'],['Overhead Triceps Extension',2,'10–15'],['Incline DB Curl',2,'10–15']]],
  ]);
});

test('return session starts at eight working sets without changing the saved routine', () => {
  const program = defaultProgram();
  const exercises = returnSession();
  assert.equal(exercises.reduce((sum, e) => sum + e.sets, 0), 8);
  assert.deepEqual(exercises.map(e => [e.sets, e.reps]), [[2,'8'],[1,'10'],[2,'12'],[1,'12'],[1,'12'],[1,'12']]);
  assert.equal(program.days[0].exercises.reduce((sum,e)=>sum+e.sets,0), 14);
});

test('workout snapshots copy the plan and progression uses stable exercise IDs', () => {
  const program = defaultProgram();
  const workout = createWorkout(program, program.days[0]);
  assert.equal(workout.exercises.length, 6);
  assert.equal(workout.exercises[0].sets.length, 3);
  const history = [{ exercises: [{ exerciseId:'barbell-bench-press', targetSets:2, sets:[
    { weight:'40', reps:'6', status:'completed' }, { weight:'40', reps:'7', status:'completed' },
  ] }] }];
  assert.deepEqual(progressionSuggestion('barbell-bench-press', history, '4–6', 2.5), { weight:42.5, previousWeight:40 });
  program.days[0].exercises[0].name = 'Changed';
  assert.equal(workout.exercises[0].name, 'Barbell Bench Press');
});

test('backup validation accepts a fresh state and rejects malformed routine data', () => {
  const state = makeInitialState();
  assert.equal(validateBackup(state), true);
  assert.equal(validateBackup({ ...state, programs:[{ id:'bad', name:'Bad', days:[{id:'day',name:'Day',exercises:[{id:'x',name:'Missing sets'}]}] }] }), false);
});
