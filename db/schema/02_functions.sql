set search_path to chuvashov_food, exts, public;

-- FOOD-102. Генератор тестовых данных =====================================================================================================
create or replace procedure insert_test_data(value int)
language plpgsql as $$
declare
    i int;
    j int;
    v_addr_ids uuid[] := array[]::uuid[];
    v_client_ids uuid[] := array[]::uuid[];
    v_rest_ids uuid[] := array[]::uuid[];
    v_courier_ids uuid[] := array[]::uuid[];
    v_cat_ids uuid[] := array[]::uuid[];
    v_prod_arr uuid[];

    v_addr uuid;
    v_client uuid;
    v_rest uuid;
    v_order uuid;
    v_prod uuid;
    v_cat uuid;
    v_courier uuid;
    v_ts timestamp;
    v_deliv timestamp;
    v_order_status order_status;
    v_entity_type entity_type;
    v_entity_id uuid;
    v_cstatus courier_status;
    v_hire date;
    v_dismiss date;
    v_amt numeric;
    v_comm numeric;
    v_total numeric;
    v_price numeric;
    v_qty numeric;
    v_n int;
    v_first_product uuid;
    v_first_price numeric;
begin
    -- 1. Адреса: value * 5
    for i in 1..(value * 5) loop
        insert into address (street, house_number, apartment_office)
        values (
            'Улица ' || i || '_' || substr(md5(exts.uuid_generate_v4()::text), 1, 6),
            (1 + floor(random() * 200))::text,
            case when random() < 0.5 then null
                 else (1 + floor(random() * 200))::text end
        )
        returning address_id into v_addr;

        v_addr_ids := array_append(v_addr_ids, v_addr);
    end loop;

    -- 2. Клиенты: value
    for i in 1..value loop
        insert into client (login, password, phone_number)
        values (
            'client_' || replace(exts.uuid_generate_v4()::text, '-', ''),
            md5(random()::text),
            '7' || lpad(floor(random() * 10000000000)::bigint::text, 10, '0')
        )
        returning client_id into v_client;

        v_client_ids := array_append(v_client_ids, v_client);
    end loop;

    -- 3. Категории: value
    for i in 1..value loop
        insert into product_category (product_category_name)
        values (
            'Категория ' || i || '_' ||
            substr(md5(exts.uuid_generate_v4()::text), 1, 6)
        )
        returning product_category_id into v_cat;

        v_cat_ids := array_append(v_cat_ids, v_cat);
    end loop;

    -- 4. Рестораны: value, первые value адресов
    for i in 1..value loop
        v_addr := v_addr_ids[i];

        insert into restaurant (
            restaurant_name, address_id, description,
            work_start, work_end,
            inn, ogrn, bank_account,
            rating, status
        )
        values (
            'Ресторан ' || i || '_' ||
            substr(md5(exts.uuid_generate_v4()::text), 1, 6),
            v_addr,
            'Описание ресторана ' || i,
            '10:00'::time,
            '22:00'::time,
            lpad((1000000000 + floor(random() * 8999999999))::bigint::text, 10, '0'),
            lpad((1000000000000 + floor(random() * 8999999999999))::bigint::text, 13, '0'),
            substr(md5(exts.uuid_generate_v4()::text), 1, 20),
            null,
            (enum_range(null::restaurant_status))[
                1 + floor(random() * cardinality(enum_range(null::restaurant_status)))::int
            ]
        )
        returning restaurant_id into v_rest;

        v_rest_ids := array_append(v_rest_ids, v_rest);
    end loop;

    -- 5. Курьеры: value, минимум один активный
    for i in 1..value loop
        v_hire := current_date - floor(random() * 180)::int;

        if i = 1 then
            v_cstatus := 'свободен';
            v_dismiss := null;
        else
            v_cstatus := (enum_range(null::courier_status))[
                1 + floor(random() * cardinality(enum_range(null::courier_status)))::int
            ];

            if v_cstatus = 'уволен' then
                v_dismiss := v_hire + floor(random() * (current_date - v_hire))::int;
            else
                v_dismiss := null;
            end if;
        end if;

        insert into courier (
            last_name, first_name, middle_name,
            phone_number, status, hire_date, dismissal_date, coefficient
        )
        values (
            'Фамилия' || i,
            'Имя' || i,
            'Отчество' || i,
            '7' || lpad(floor(random() * 10000000000)::bigint::text, 10, '0'),
            v_cstatus,
            v_hire,
            v_dismiss,
            0.1
        )
        returning courier_id into v_courier;

        v_courier_ids := array_append(v_courier_ids, v_courier);
    end loop;

    -- 6. client_address: каждому клиенту по 4 адреса из оставшихся value * 4
    for i in 1..value loop
        for j in 1..4 loop
            insert into client_address (client_id, address_id)
            values (
                v_client_ids[i],
                v_addr_ids[value + (i - 1) * 4 + j]
            );
        end loop;
    end loop;

    -- 7. Блюда: value * 5, первые value — по одному на ресторан
    for i in 1..(value * 5) loop
        if i <= value then
            v_rest := v_rest_ids[i];
        else
            v_rest := v_rest_ids[1 + floor(random() * value)::int];
        end if;

        v_cat := v_cat_ids[1 + floor(random() * value)::int];
        v_price := round((300 + random() * 4700)::numeric, 2);

        insert into product (
            product_name, product_category_id, price, restaurant_id,
            photo_url, rating, status, description
        )
        values (
            'Блюдо ' || i || '_' ||
            substr(md5(exts.uuid_generate_v4()::text), 1, 4),
            v_cat,
            v_price,
            v_rest,
            case when random() < 0.5 then null
                 else 'https://cdn.foodexpress.ru/img/' ||
                      md5(exts.uuid_generate_v4()::text) || '.jpg' end,
            null,
            (enum_range(null::product_status))[
                1 + floor(random() * cardinality(enum_range(null::product_status)))::int
            ],
            'Описание блюда ' || i
        );
    end loop;

    -- 8. Заказы: value * 5
    for i in 1..(value * 5) loop
        v_client := v_client_ids[1 + floor(random() * value)::int];

        select address_id into v_addr
        from client_address
        where client_id = v_client
        order by random()
        limit 1;

        v_rest := v_rest_ids[1 + floor(random() * value)::int];
        v_courier := v_courier_ids[1 + floor(random() * value)::int];

        v_ts := localtimestamp
                - (5 + floor(random() * 165))::int * interval '1 day'
                - floor(random() * 86400)::int * interval '1 second';

        v_order_status := (enum_range(null::order_status))[
            1 + floor(random() * cardinality(enum_range(null::order_status)))::int
        ];

        if v_order_status = 'доставлен' then
            v_deliv := v_ts + (1 + floor(random() * 2))::int * interval '1 day';
        else
            v_deliv := null;
        end if;

        insert into "order" (
            courier_id, client_id, address_id, restaurant_id,
            order_timestamp, delivery_timestamp,
            order_amount, commission, total_amount,
            status, pay_status, description
        )
        values (
            v_courier, v_client, v_addr, v_rest,
            v_ts, v_deliv,
            1000, 100, 1100,
            v_order_status, 'ожидает', 'Тестовый заказ'
        )
        returning order_id into v_order;

        -- 8.1. Состав заказа: 1..5 уникальных блюд из этого ресторана
        select count(*) into v_n
        from product
        where restaurant_id = v_rest;

        v_n := least(1 + floor(random() * 5)::int, v_n);

        select array_agg(product_id) into v_prod_arr
        from (
            select product_id
            from product
            where restaurant_id = v_rest
            order by random()
            limit v_n
        ) s;

        v_amt := 0;
        v_first_product := null;
        v_first_price := null;

        for j in 1..array_length(v_prod_arr, 1) loop
            v_prod := v_prod_arr[j];

            select price into v_price
            from product
            where product_id = v_prod;

            v_qty := round((1 + random() * 2)::numeric, 2);

            insert into order_structure (order_id, product_id, restaurant_id, quantity)
            values (v_order, v_prod, v_rest, v_qty);

            v_amt := v_amt + v_price * v_qty;

            if v_first_product is null then
                v_first_product := v_prod;
                v_first_price := v_price;
            end if;
        end loop;

        if v_amt < 910 then
            v_qty := ceil((910 - v_amt) / v_first_price);

            update order_structure
            set quantity = quantity + v_qty
            where order_id = v_order
              and product_id = v_first_product;
        end if;

        select sum(p.price * os.quantity) into v_amt
        from order_structure os
        join product p on p.product_id = os.product_id
        where os.order_id = v_order;

        v_amt := round(v_amt, 2);
        v_comm := round(v_amt * 0.10, 2);
        v_total := round(v_amt + v_comm, 2);

        update "order"
        set order_amount = v_amt,
            commission = v_comm,
            total_amount = v_total
        where order_id = v_order;

        -- 8.2. Оплата: ровно одна успешная попытка на заказ
        insert into payment (
            order_id, payment_type, amount,
            transaction_ref, transaction_timestamp, status
        )
        values (
            v_order,
            (enum_range(null::payment_type))[
                1 + floor(random() * cardinality(enum_range(null::payment_type)))::int
            ],
            v_total,
            'tx_' || replace(exts.uuid_generate_v4()::text, '-', ''),
            v_ts + floor(random() * 3600)::int * interval '1 second',
            'успех'
        );

        update "order"
        set pay_status = 'оплачен'
        where order_id = v_order;

        -- 8.3. Отзыв: один на заказ
        if i % 3 = 0 then
            v_entity_type := 'блюдо';
            v_entity_id := v_first_product;
        elsif i % 3 = 1 then
            v_entity_type := 'ресторан';
            v_entity_id := v_rest;
        else
            v_entity_type := 'заказ';
            v_entity_id := v_order;
        end if;

        insert into review (
            client_id, review_timestamp, entity_id, entity_type,
            order_id, description, photo_url, rating
        )
        values (
            v_client,
            v_ts + interval '3 days',
            v_entity_id,
            v_entity_type,
            v_order,
            'Отзыв к заказу ' || i,
            case when random() < 0.5 then null
                 else 'https://cdn.foodexpress.ru/review/' ||
                      md5(exts.uuid_generate_v4()::text) || '.jpg' end,
            round((1 + random() * 4)::numeric, 1)
        );
    end loop;

    -- 9. courier_pay за последние 6 месяцев
    with months as (
        select generate_series(
            date_trunc('month', current_date) - interval '5 months',
            date_trunc('month', current_date),
            interval '1 month'
        ) as m
    ),
    stats as (
        select
            c.courier_id,
            m.m,
            coalesce(
                cp.coefficient_used,
                case when m.m = date_trunc('month', current_date)
                     then c.coefficient
                     else 0.1
                end
            ) as coef_used,
            coalesce(sum(o.commission), 0) as comm_sum
        from courier c
        cross join months m
        left join courier_pay cp
            on cp.courier_id = c.courier_id
           and cp.year = extract(year from m.m)::int
           and cp.month = extract(month from m.m)::int
        left join "order" o
            on o.courier_id = c.courier_id
           and o.status = 'доставлен'
           and date_trunc('month', o.order_timestamp) = m.m
        group by c.courier_id, c.coefficient, m.m, cp.coefficient_used
    )
    insert into courier_pay (year, month, courier_id, amount, coefficient_used)
    select
        extract(year from m)::int,
        extract(month from m)::int,
        courier_id,
        round(comm_sum * coef_used, 2),
        coef_used
    from stats
    on conflict (year, month, courier_id) do update
    set amount = excluded.amount,
        coefficient_used = excluded.coefficient_used;

    -- 10. coefficient на следующий месяц
    with cur as (
        select
            c.courier_id,
            c.status,
            count(o.order_id) as cnt
        from courier c
        left join "order" o
            on o.courier_id = c.courier_id
           and o.status = 'доставлен'
           and o.order_timestamp >= date_trunc('month', current_date)
           and o.order_timestamp <  date_trunc('month', current_date) + interval '1 month'
        group by c.courier_id, c.status
    )
    update courier c
    set coefficient = case
        when cur.cnt <= 150 then 0.1
        when cur.cnt <= 250 then 0.2
        when cur.cnt <= 500 then 0.3
        else 0.5
    end
    from cur
    where c.courier_id = cur.courier_id
      and c.status != 'уволен';
end;
$$;

-- FOOD-103. Очистка тестовых данных =====================================================================================================
create or replace procedure erase_test_data()
language plpgsql as $$
begin
    truncate table
        review,
        payment,
        order_structure,
        "order",
        courier_pay,
        product,
        product_category,
        restaurant,
        courier,
        client_address,
        address,
        client
    cascade;
end;
$$;

-- FOOD-104. Добавление блюда =====================================================================================================
create or replace procedure add_product(
    p_name varchar,
    p_product_category_id uuid,
    p_price numeric,
    p_restaurant_id uuid,
    p_rating numeric default null,
    p_status product_status default 'доступно',
    p_description text default 'Описание не указано',
    p_photo_url text default null
)
language plpgsql as $$
begin
    insert into product (
        product_name, product_category_id, price, restaurant_id,
        rating, status, description, photo_url
    )
    values (
        p_name,
        p_product_category_id,
        p_price,
        p_restaurant_id,
        p_rating,
        p_status,
        p_description,
        p_photo_url
    );
exception
    when foreign_key_violation then
        raise exception 'add_product: ресторан или категория не существуют (%)', sqlerrm
            using errcode = sqlstate;
    when check_violation then
        raise exception 'add_product: нарушено ограничение (%)', sqlerrm
            using errcode = sqlstate;
    when not_null_violation then
        raise exception 'add_product: обязательное поле не заполнено (%)', sqlerrm
            using errcode = sqlstate;
end;
$$;

-- FOOD-105. Триггер пересчёта рейтинга =====================================================================================================
create or replace function recalc_rating(p_type entity_type, p_id uuid)
returns void
language plpgsql as $$
begin
    if p_type = 'блюдо' then
        update product
        set rating = (
            select round(avg(r.rating), 2)
            from review r
            where r.entity_type = 'блюдо'
              and r.entity_id = p_id
        )
        where product_id = p_id;

    elsif p_type = 'ресторан' then
        update restaurant
        set rating = (
            select round(avg(r.rating), 2)
            from review r
            where r.entity_type = 'ресторан'
              and r.entity_id = p_id
        )
        where restaurant_id = p_id;
    end if;
end;
$$;

create or replace function rating_change()
returns trigger
language plpgsql as $$
begin
    if tg_op in ('UPDATE', 'DELETE') then
        perform recalc_rating(old.entity_type, old.entity_id);
    end if;

    if tg_op in ('INSERT', 'UPDATE') then
        perform recalc_rating(new.entity_type, new.entity_id);
    end if;

    if tg_op = 'DELETE' then
        return old;
    else
        return new;
    end if;
end;
$$;

drop trigger if exists trg_rating_change on review;
create trigger trg_rating_change
after insert or update or delete on review
for each row execute function rating_change();

-- Валидация отзыва: BR-9.2
create or replace function review_validate()
returns trigger
language plpgsql as $$
declare
    v_order_client uuid;
    v_order_rest uuid;
begin
    select client_id, restaurant_id
    into v_order_client, v_order_rest
    from "order"
    where order_id = new.order_id;

    if v_order_client is null then
        raise exception 'review: заказ % не найден', new.order_id;
    end if;

    if new.client_id != v_order_client then
        raise exception 'review: клиент не является владельцем заказа';
    end if;

    if new.entity_type = 'заказ' then
        if new.entity_id != new.order_id then
            raise exception 'review: отзыв на заказ должен ссылаться на order_id';
        end if;
    elsif new.entity_type = 'ресторан' then
        if new.entity_id != v_order_rest then
            raise exception 'review: ресторан не совпадает с рестораном заказа';
        end if;
    elsif new.entity_type = 'блюдо' then
        if not exists (
            select 1
            from order_structure
            where order_id = new.order_id
              and product_id = new.entity_id
        ) then
            raise exception 'review: блюдо не входит в заказ';
        end if;
    end if;

    return new;
end;
$$;

drop trigger if exists trg_review_validate on review;
create trigger trg_review_validate
before insert or update on review
for each row execute function review_validate();

-- FOOD-106. Статистика по ресторанам =====================================================================================================
create or replace function get_statistic()
returns table (
    restaurant_name varchar,
    best_product_name varchar,
    total_amount numeric,
    avg_amount numeric,
    best_user varchar
)
language sql as $$
with delivered as (
    select order_id, restaurant_id, client_id, total_amount
    from "order"
    where status = 'доставлен'
),
rest_totals as (
    select
        restaurant_id,
        sum(total_amount) as total_amount,
        avg(total_amount) as avg_amount
    from delivered
    group by restaurant_id
),
prod_qty as (
    select
        d.restaurant_id,
        p.product_id,
        p.product_name,
        sum(os.quantity) as qty
    from delivered d
    join order_structure os on os.order_id = d.order_id
    join product p on p.product_id = os.product_id
    group by d.restaurant_id, p.product_id, p.product_name
),
best_prod as (
    select distinct on (restaurant_id)
        restaurant_id,
        product_name
    from prod_qty
    order by restaurant_id, qty desc, random()
),
user_cnt as (
    select
        d.restaurant_id,
        c.client_id,
        c.login,
        count(*) as order_count
    from delivered d
    join client c on c.client_id = d.client_id
    group by d.restaurant_id, c.client_id, c.login
),
best_usr as (
    select distinct on (restaurant_id)
        restaurant_id,
        login
    from user_cnt
    order by restaurant_id, order_count desc, random()
)
select
    r.restaurant_name,
    bp.product_name,
    coalesce(rt.total_amount, 0)::numeric,
    coalesce(rt.avg_amount, 0)::numeric,
    bu.login
from restaurant r
left join rest_totals rt on rt.restaurant_id = r.restaurant_id
left join best_prod bp on bp.restaurant_id = r.restaurant_id
left join best_usr bu on bu.restaurant_id = r.restaurant_id;
$$;

-- FOOD-107. Зарплата курьеров ===========================================================================================================
create or replace procedure courier_salary()
language plpgsql as $$
declare
    v_year int := extract(year from current_date)::int;
    v_month int := extract(month from current_date)::int;
begin
    insert into courier_pay (year, month, courier_id, amount, coefficient_used)
    select
        v_year,
        v_month,
        c.courier_id,
        round(coalesce(cp.coefficient_used, c.coefficient) * coalesce(sum(o.commission), 0), 2),
        coalesce(cp.coefficient_used, c.coefficient)
    from courier c
    left join courier_pay cp
        on cp.courier_id = c.courier_id
       and cp.year = v_year
       and cp.month = v_month
    left join "order" o
        on o.courier_id = c.courier_id
       and o.status = 'доставлен'
       and o.order_timestamp >= date_trunc('month', current_date)
       and o.order_timestamp <  date_trunc('month', current_date) + interval '1 month'
    group by c.courier_id, c.coefficient, cp.coefficient_used
    on conflict (year, month, courier_id) do update
    set amount = excluded.amount,
        coefficient_used = excluded.coefficient_used;

    update courier c
    set coefficient = case
        when s.cnt <= 150 then 0.1
        when s.cnt <= 250 then 0.2
        when s.cnt <= 500 then 0.3
        else 0.5
    end
    from (
        select
            c2.courier_id,
            count(o.order_id) as cnt
        from courier c2
        left join "order" o
            on o.courier_id = c2.courier_id
           and o.status = 'доставлен'
           and o.order_timestamp >= date_trunc('month', current_date)
           and o.order_timestamp <  date_trunc('month', current_date) + interval '1 month'
        group by c2.courier_id
    ) s
    where c.courier_id = s.courier_id
      and c.status != 'уволен';
end;
$$;

-- FOOD-108. Отчёт «сколько денег» ========================================================================================================
create or replace view how_much_money as
with recursive bounds as (
    select
        date_trunc('month', min(order_timestamp))::date as first_m,
        date_trunc('month', max(order_timestamp))::date as last_m
    from "order"
    where status = 'доставлен'
),
months as (
    select first_m as m
    from bounds
    where first_m is not null
    union all
    select (m + interval '1 month')::date
    from months, bounds
    where m < bounds.last_m
),
order_stats as (
    select
        date_trunc('month', order_timestamp)::date as m,
        sum(order_amount) as sum_no_comm,
        sum(total_amount) as sum_with_comm
    from "order"
    where status = 'доставлен'
    group by 1
),
pay_stats as (
    select
        make_date(year, month, 1) as m,
        sum(amount) as c_pay
    from courier_pay
    group by 1
)
select
    to_char(mo.m, 'YYYY-MM') as year_month,
    coalesce(os.sum_no_comm, 0)::numeric as sum_no_commission,
    coalesce(os.sum_with_comm, 0)::numeric as sum_with_commission,
    (coalesce(os.sum_with_comm, 0) - coalesce(os.sum_no_comm, 0))::numeric as commission,
    lag(coalesce(os.sum_with_comm, 0) - coalesce(os.sum_no_comm, 0))
        over (order by mo.m) as prev_commission,
    (coalesce(os.sum_with_comm, 0) - coalesce(os.sum_no_comm, 0))
        - lag(coalesce(os.sum_with_comm, 0) - coalesce(os.sum_no_comm, 0))
          over (order by mo.m) as commission_diff,
    coalesce(ps.c_pay, 0)::numeric as courier_pay,
    (coalesce(os.sum_with_comm, 0) - coalesce(os.sum_no_comm, 0))
        - coalesce(ps.c_pay, 0) as net_profit
from months mo
left join order_stats os on os.m = mo.m
left join pay_stats ps on ps.m = mo.m;
