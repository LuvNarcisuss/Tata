grant delete on public.tata_reports to authenticated;
create policy withdraw_own_open_report on public.tata_reports
for delete to authenticated
using (owner = (select auth.uid()) and status = 'open');
