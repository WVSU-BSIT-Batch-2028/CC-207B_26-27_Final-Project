import {render,screen,cleanup} from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import {MemoryRouter,Routes,Route} from 'react-router-dom';
import {beforeEach,afterEach,it,expect,vi} from 'vitest';
import {StoreProvider} from '../core';
import {ProcessList,ProcessDetails,processLinks,processOffices} from './Processes';
import {liveProcesses,liveProcess} from '../../lib/data/live';
import type {ProcessGuide} from '../../lib/types';
vi.mock('../../lib/data/live',async original=>({...await original<object>(),isLiveConfigured:true,liveProcesses:vi.fn(),liveProcess:vi.fn()}));
const guide:ProcessGuide={id:'leave_of_absence',name:'Leave of Absence',summary:'Request leave.',requirements:[{position:1,kind:'document',text:'Signed petition'}],steps:[{position:1,title:'Submit to Registrar',action:'Visit the Registrar.'}],isDemo:false};
beforeEach(()=>{localStorage.clear();vi.mocked(liveProcesses).mockResolvedValue([guide]);vi.mocked(liveProcess).mockResolvedValue(guide);});
afterEach(cleanup);
it('demo process list uses labelled fixtures without Supabase requests',async()=>{
 vi.mocked(liveProcesses).mockClear();render(<MemoryRouter><StoreProvider mode="demo"><ProcessList query="transcript"/></StoreProvider></MemoryRouter>);
 expect(await screen.findByText('Request a Transcript of Records →')).toBeInTheDocument();
 expect(screen.getByText(/sample guides/)).toBeInTheDocument();expect(liveProcesses).not.toHaveBeenCalled();
});
it('live guides show forms, clipped office previews, and saved completion',async()=>{
 render(<MemoryRouter initialEntries={['/directory/process/leave_of_absence']}><StoreProvider mode="live"><Routes><Route path="/directory/process/:id" element={<ProcessDetails/>}/></Routes></StoreProvider></MemoryRouter>);
 expect(await screen.findByRole('heading',{name:'Leave of Absence'})).toBeInTheDocument();
 expect(screen.getByRole('link',{name:/Leave of Absence · REG-SOI-02-F07/})).toHaveAttribute('target','_blank');
 expect(screen.getByRole('link',{name:'View Registrar on map'})).toHaveAttribute('href',expect.stringContaining('room=office-administration-f1-registrar'));
 await userEvent.click(screen.getByLabelText('Mark completed'));
 expect(JSON.parse(localStorage.getItem('wf-live-state-v1')!).procDone.leave_of_absence).toEqual([1]);
});
it('map and form helpers avoid unknown office pins and use official URLs',()=>{
 expect(processOffices({position:1,title:'Visit instructor',action:'Ask your instructor.'})).toEqual([]);
 expect(processLinks(guide).every(r=>new URL(r.url).hostname==='wvsu.edu.ph')).toBe(true);
});
