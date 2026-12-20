-- FOOD-109. Создание пользователя inspector и выдача прав.

do $$
begin
    if not exists (select 1 from pg_roles where rolname = 'inspector') then
        create role inspector login password 'NetoSQL2025';
    else
        alter role inspector with login password 'NetoSQL2025';
    end if;
end;
$$;

alter role inspector set search_path to chuvashov_food, exts, public;

grant usage on schema chuvashov_food to inspector;
grant all privileges on schema chuvashov_food to inspector;

grant usage on schema exts to inspector;
grant usage on schema information_schema to inspector;
grant usage on schema pg_catalog to inspector;

grant execute on all functions in schema exts to inspector;

grant all privileges on all tables in schema chuvashov_food to inspector;
grant all privileges on all sequences in schema chuvashov_food to inspector;
grant execute on all functions in schema chuvashov_food to inspector;
grant execute on all procedures in schema chuvashov_food to inspector;
