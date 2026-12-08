-- Bind the private function at definition time. Callers do not receive private schema access.
create or replace function public.tata_hidden_subjects() returns table(subject text)
language sql stable security invoker set search_path=''
begin atomic
 select * from tata_private.hidden_subjects();
end;
