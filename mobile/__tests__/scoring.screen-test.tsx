import React from 'react';
import {describe,it,expect,jest,beforeEach} from '@jest/globals';
import {render,screen,fireEvent,waitFor,act} from '@testing-library/react-native';
import {createMatch} from '../src/features/matches/matchSetup';
import {record,type Match} from '@crick-routes/core/src/scoring/match';
import MatchScreen from '../src/features/matches/MatchScreen';
let mockAccount:{id:string}|null=null;
jest.mock('../src/data/auth',()=>({auth:{get:async()=>({currentId:mockAccount?.id??null,accounts:mockAccount?[mockAccount]:[]})}}));
jest.mock('../src/data/cloudSync',()=>({queueMatchForSync:async()=>{}}));
const mockSave=jest.fn<(match:Match,revision:number)=>Promise<number>>();
let mockMatch:Match;
let mockParams:{matchId?:string}={};
jest.mock('expo-router',()=>({router:{navigate:jest.fn()},useLocalSearchParams:()=>mockParams,useFocusEffect:(callback:()=>void)=>require('react').useEffect(callback,[callback])}));
jest.mock('../src/data/database',()=>({database:async()=>({matches:{get:async()=>({match:mockMatch,revision:1}),list:async()=>[{match:mockMatch,revision:1}],save:(m:Match,r:number)=>mockSave(m,r)},roster:{get:async()=>({teams:mockMatch.teams,players:mockMatch.players,revision:1})}})}));
beforeEach(()=>{mockAccount=null;mockParams={};mockSave.mockReset();mockSave.mockResolvedValue(2);mockMatch=createMatch({id:'m1',date:'2026-10-12T00:00:00Z',teams:[{id:'a',name:'Aces',shortName:'AC'},{id:'b',name:'Bees',shortName:'BE'}],overs:2,playersPerSide:2,format:'standard'});mockMatch=record(mockMatch,{type:'toss',winner:'a',decision:'bat'});mockMatch=record(mockMatch,{type:'startInnings',batting:'a',striker:mockMatch.teams[0].playerIDs[0],nonStriker:mockMatch.teams[0].playerIDs[1],bowler:mockMatch.teams[1].playerIDs[0]});});
async function open(){await render(<MatchScreen/>);await fireEvent.press(await screen.findByRole('button',{name:/AC v BE/}));}
describe('scoring persistence UI',()=>{
 it('rejects a scoring write if the account changed after opening',async()=>{mockAccount={id:'owner'};mockMatch.config.ownerAccountID='owner';await open();mockAccount={id:'other'};await fireEvent.press(screen.getByRole('button',{name:'4'}));await waitFor(()=>expect(screen.getByText('Only the match owner or an assigned scorer can change this match.')).toBeTruthy());expect(mockSave).not.toHaveBeenCalled();});
 it('shows owned matches as read only for other accounts',async()=>{mockMatch.config.ownerAccountID='owner';await open();expect(screen.getByText(/Read only/)).toBeTruthy();await fireEvent.press(screen.getByRole('button',{name:'4'}));expect(mockSave).not.toHaveBeenCalled();});
 it('records retirement without adding a delivery',async()=>{await open();await fireEvent.press(screen.getByRole('button',{name:'Retire striker hurt'}));await waitFor(()=>expect(mockSave).toHaveBeenCalledTimes(1));expect(mockSave.mock.calls[0][0].events.at(-1)).toEqual({type:'retiredHurt',player:mockMatch.teams[0].playerIDs[0]});});
 it('accepts a delivery only once while the durable save is pending',async()=>{let resolve!:(n:number)=>void;mockSave.mockImplementation(()=>new Promise<number>(r=>{resolve=r;}));await open();const button=screen.getByRole('button',{name:'4'});await fireEvent.press(button);await fireEvent.press(button);expect(mockSave).toHaveBeenCalledTimes(1);expect(screen.getByText('0/0')).toBeTruthy();await act(async()=>resolve(2));expect(screen.getByText('4/0')).toBeTruthy();});
 it('shows a failed save and retains the last accepted score',async()=>{mockSave.mockRejectedValue(new Error('Disk full'));await open();await fireEvent.press(screen.getByRole('button',{name:'4'}));await waitFor(()=>expect(screen.getByText('Disk full')).toBeTruthy());expect(screen.getByText('0/0')).toBeTruthy();});
 it('resumes the match selected from the Home card',async()=>{mockParams={matchId:'m1'};await render(<MatchScreen/>);expect(await screen.findByRole('button',{name:'Dot'})).toBeTruthy();});
});
