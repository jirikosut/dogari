\set ON_ERROR_STOP 0
-- uživatelé: admin, chovatel Zlaté hřívy, majitel psa Cora, cizí
insert into auth.users (id, email) values
 ('00000000-0000-0000-0000-00000000000a','admin@x.cz'),
 ('00000000-0000-0000-0000-00000000000b','chovatel@x.cz'),
 ('00000000-0000-0000-0000-00000000000c','majitel@x.cz'),
 ('00000000-0000-0000-0000-00000000000d','cizi@x.cz');
update profiles set is_admin = true where email = 'admin@x.cz';
update profiles set gdpr_consent_at = now() where email <> 'cizi@x.cz';
insert into kennel_members select id, '00000000-0000-0000-0000-00000000000b' from kennels where slug = 'zlata-hriva';
insert into dog_owners select id, '00000000-0000-0000-0000-00000000000c' from dogs where call_name = 'Cora';

\echo '--- anon čte katalog, nevidí signups, může vložit signup'
set role anon; select set_config('request.jwt.claim.sub', '', false);
select count(*) as psi from dogs;
select count(*) as signups_visible from signups;
insert into signups (name, email, role, missing, wants_account, consent) values ('Test', 't@x.cz', 'chovatel', 'chybí mi přehled vrhů', true, true);
\echo 'anon update dogs (má změnit 0 řádků):'
update dogs set name = 'HACK' where call_name = 'Cora';
reset role;

\echo '--- majitel: přímý zápis do psa nejde, návrh ano'
set role authenticated; select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000c', false);
update dogs set name = 'HACK' where call_name = 'Cora';
select count(*) as hacked from dogs where name = 'HACK';
insert into change_requests (entity_type, entity_id, op, payload, note)
  select 'dog', id, 'update', '{"titles":"Ch.CZ","about":"Milá fena","verified":true,"is_admin":true}', 'Získala šampionát' from dogs where call_name = 'Cora';
\echo 'majitel se zkusí udělat adminem (má selhat):'
update profiles set is_admin = true where id = auth.uid();
\echo 'majitel zkusí schválit (má selhat):'
select review_change_request((select id from change_requests limit 1), true);
select count(*) as moje_navrhy from change_requests;
reset role;

\echo '--- cizí bez souhlasu: návrh nejde'
set role authenticated; select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000d', false);
insert into change_requests (entity_type, entity_id, op, payload) select 'dog', id, 'update', '{"about":"x"}' from dogs limit 1;
select count(*) as vidi_cizi_navrhy from change_requests;
reset role;

\echo '--- chovatel: založí vrh své stanice, cizí stanice nejde'
set role authenticated; select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000b', false);
insert into litters (kennel_id, letter, status, expected_date, created_by) select id, 'K', 'planned', '2027-05-01', auth.uid() from kennels where slug = 'zlata-hriva';
insert into litters (kennel_id, letter, status, created_by) select id, 'X', 'planned', auth.uid() from kennels where slug = 'bohemia-giants';
insert into dogs (name, sex, kennel_id, created_by, color) select 'Kiki Zlatá hříva', 'F', id, auth.uid(), 'zluta' from kennels where slug = 'zlata-hriva';
\echo 'chovatel zkusí upravit ověřeného psa své stanice (0 řádků):'
update dogs set about = 'x' where call_name = 'Hugo';
reset role;

\echo '--- admin schválí návrh; verified a is_admin z payloadu se nepropíšou'
set role authenticated; select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', false);
select review_change_request((select id from change_requests limit 1), true, 'OK, doloženo', false) is not null as applied;
select call_name, titles, about, verified from dogs where call_name = 'Cora';
select op, change_request_id is not null as z_navrhu, new_data->>'titles' as titles from audit_log where entity_type = 'dog' order by id desc limit 1;
\echo 'admin: nový pes návrhem (create):'
reset role;
set role authenticated; select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000c', false);
insert into change_requests (entity_type, op, payload) values ('dog', 'create', '{"name":"Nový Pes","sex":"M","color":"modra","_i_am_owner":true}');
reset role;
set role authenticated; select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', false);
select review_change_request((select id from change_requests where op='create'), true, null, true) is not null as created;
select name, verified, (select count(*) from dog_owners o where o.dog_id = d.id) as owners from dogs d where name = 'Nový Pes';
select count(*) as signups_admin from signups;
select * from pending_counts;
reset role;
\echo '--- výsledek z nové akce'
set role authenticated; select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000c', false);
insert into change_requests (entity_type, op, payload) select 'event_result', 'create', jsonb_build_object('dog_id', id, 'grade', 'V', 'placement', 1, 'awards', 'CAC', '_new_event', jsonb_build_object('kind','show','name','Nová výstava','event_date','2026-11-01','place','Praha')) from dogs where call_name='Cora';
reset role;
set role authenticated; select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-00000000000a', false);
select review_change_request((select id from change_requests where entity_type='event_result'), true, null, true) is not null as result_created;
select e.name, r.awards, r.verified from event_results r join events e on e.id = r.event_id where e.name = 'Nová výstava';
reset role;
