import {render,screen,waitFor,cleanup,within} from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import {MemoryRouter} from 'react-router-dom';
import {afterEach,beforeEach,describe,it,expect,vi} from 'vitest';
import {mergeTimetables} from './account';
import type {Subject} from '../core';
const course:Subject={code:'CIT 213',title:'Programming',m:[[1,'9 AM','10 AM','ICT 306'],[3,'9 AM','10 AM','ICT 306']]};
beforeEach(()=>{localStorage.clear();vi.stubEnv('VITE_SUPABASE_URL','');vi.stubEnv('VITE_SUPABASE_ANON_KEY','');});
afterEach(()=>{cleanup();vi.unstubAllEnvs();});
describe('shared timetable features',()=>{
 it('appends new classes without duplicating equivalent times and room codes',()=>{
   const result=mergeTimetables([course],[{...course,m:[[1,'9:00 AM','10:00 AM','ict306'],[5,'9 AM','10 AM','QH 1']]}]);
   expect(result[0].m).toHaveLength(3);expect(course.m).toHaveLength(2);
 });
 it('edits an uploaded class and persists only the selected meeting room',async()=>{
   const unordered: Subject = { ...course, m: [
     [3, '9 AM', '10 AM', 'ICT 306', 'Prof. Reyes'],
     [1, '9 AM', '10 AM', 'NAB 201', 'Prof. Cruz'],
   ] };
   localStorage.setItem('wf-live-state-v1',JSON.stringify({saved:[unordered]}));
   const {default:App}=await import('../../App');
   render(<MemoryRouter initialEntries={['/class/CIT%20213/0']}><App mode="live"/></MemoryRouter>);
   const user = userEvent.setup();
   const days = within(screen.getByRole('group', { name: 'Meeting' })).getAllByRole('button');
   expect(days.map(button => button.textContent)).toEqual(['Monday', 'Wednesday']);
   expect(days[1]).toHaveAttribute('aria-pressed', 'true');
   await user.click(days[0]);
   expect(screen.getByRole('button', { name: /Monday/ })).toHaveAttribute('aria-pressed', 'true');
   await user.click(screen.getByRole('button',{name:'Edit class details'}));
   const dialog = screen.getByRole('dialog', { name: 'Edit class details' });
   expect(within(dialog).queryByLabelText('Professor name')).not.toBeInTheDocument();
   expect(within(dialog).getByLabelText('Room / classroom code')).toHaveValue('NAB 201');
   await user.clear(screen.getByLabelText('Description'));await user.type(screen.getByLabelText('Description'),'Updated subject');
   await user.clear(screen.getByLabelText('Room / classroom code'));await user.type(screen.getByLabelText('Room / classroom code'),'QH 1');
   await user.click(screen.getByRole('button',{name:'Save changes'}));
   await waitFor(()=>expect(screen.getByRole('heading',{name:'Updated subject'})).toBeInTheDocument());
   const saved=JSON.parse(localStorage.getItem('wf-live-state-v1')!).saved;
   expect(saved[0].m[0].slice(3)).toEqual(['ICT 306', 'Prof. Reyes']);
   expect(saved[0].m[1].slice(3)).toEqual(['QH 1', 'Prof. Cruz']);
   expect(screen.getByRole('link', { name: 'Find classroom' })).toHaveAttribute('href', expect.stringContaining('QH%201'));
 });
 it('cancels the professor draft and saves or clears the professor across meetings', async () => {
   localStorage.setItem('wf-live-state-v1', JSON.stringify({ saved: [course] }));
   const { default: App } = await import('../../App');
   render(<MemoryRouter initialEntries={['/class/CIT%20213/0']}><App mode="live" /></MemoryRouter>);
   const user = userEvent.setup();
   await user.click(screen.getByRole('button', { name: 'Add a professor' }));
   const dialog = screen.getByRole('dialog', { name: 'Professor for CIT 213' });
   expect(within(dialog).queryByLabelText('Room / classroom code')).not.toBeInTheDocument();
   await user.type(within(dialog).getByLabelText('Professor name'), 'Prof. Cruz');
   await user.click(within(dialog).getByRole('button', { name: 'Cancel' }));
   expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
   await user.click(screen.getByRole('button', { name: 'Add a professor' }));
   expect(screen.getByLabelText('Professor name')).toHaveValue('');
   await user.type(screen.getByLabelText('Professor name'), 'Prof. Reyes');
   await user.click(screen.getByRole('button', { name: 'Save changes' }));
   await user.click(await screen.findByRole('button', { name: 'Edit professor, Prof. Reyes' }));
   const stored = () => JSON.parse(localStorage.getItem('wf-live-state-v1')!).saved[0] as Subject;
   expect(stored().m).toEqual(course.m.map(meeting => [...meeting, 'Prof. Reyes']));
   await user.clear(screen.getByLabelText('Professor name'));
   await user.click(screen.getByRole('button', { name: 'Save changes' }));
   await screen.findByRole('button', { name: 'Add a professor' });
   expect(stored().m).toEqual(course.m.map(meeting => [...meeting, null]));
 });
 it('places append and replacement controls in My Schedule and enables live upload',async()=>{
   localStorage.setItem('wf-live-state-v1',JSON.stringify({saved:[course]}));
   const {default:App}=await import('../../App');
   render(<MemoryRouter initialEntries={['/schedule?view=week&day=1']}><App mode="live"/></MemoryRouter>);
   const user=userEvent.setup();
   expect(screen.getByRole('link',{name:'Replace timetable'})).toHaveAttribute('href','/scan?replace=1');
   await user.click(screen.getByRole('link',{name:'Upload additional classes'}));
   expect(screen.getByLabelText('Timetable file')).toBeInTheDocument();
 });
});
