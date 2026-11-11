-- Fix recursive RLS policies introduced by self-referencing subqueries.
--
-- Security-definer helpers evaluate membership/admin lookups with row-level
-- security disabled, while the policies still restrict the caller's result.

create or replace function public.is_approved_library_member(
  p_library_id uuid
) returns boolean
language sql
stable
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
  select exists (
    select 1
    from public.library_members
    where library_id = p_library_id
      and user_id = auth.uid()
      and approval_status = 'approved'
  );
$$;

create or replace function public.is_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_catalog
set row_security = off
as $$
  select exists (
    select 1
    from public.admin_users
    where id = auth.uid()
  );
$$;

revoke all on function public.is_approved_library_member(uuid) from public;
grant execute on function public.is_approved_library_member(uuid)
  to anon, authenticated;

revoke all on function public.is_platform_admin() from public;
grant execute on function public.is_platform_admin()
  to anon, authenticated;

drop policy if exists "Approved members can view their own library"
  on public.libraries;

create policy "Approved members can view their own library"
  on public.libraries for select
  using (public.is_approved_library_member(libraries.id));

drop policy if exists "Approved members can view memberships of their own library"
  on public.library_members;

create policy "Approved members can view memberships of their own library"
  on public.library_members for select
  using (public.is_approved_library_member(library_members.library_id));

drop policy if exists "Admins can view admin_users"
  on public.admin_users;

create policy "Admins can view admin_users"
  on public.admin_users for select
  using (public.is_platform_admin());
