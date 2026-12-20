-- Практическое задание 2. Студент: Чувашов А.А.
-- FOOD-101. Создание схемы, типов и таблиц.

create schema if not exists chuvashov_food;
set search_path to chuvashov_food, exts, public;

-- Создание enum-типов
create type restaurant_status as enum ('активен', 'неактивен');
create type product_status as enum ('доступно', 'нет_в_наличии', 'архив');
create type courier_status as enum ('свободен', 'занят', 'на_доставке', 'уволен');
create type order_status as enum ('создан', 'готовится', 'в_доставке', 'доставлен', 'отменён');
create type pay_status as enum ('ожидает', 'оплачен', 'ошибка');
create type payment_status as enum ('успех', 'ошибка', 'в_обработке');
create type payment_type as enum ('карта', 'наличные', 'безнал');
create type entity_type as enum ('блюдо', 'ресторан', 'заказ');

-- Клиенты
create table client (
    client_id uuid primary key default exts.uuid_generate_v4(),
    login varchar(50) not null unique,
    password varchar(32) not null check (length(password) = 32),
    phone_number varchar(11) not null unique check (phone_number ~ '^[0-9]{11}$')
);

-- Адреса
create table address (
    address_id uuid primary key default exts.uuid_generate_v4(),
    street varchar(100) not null,
    house_number varchar(20) not null,
    apartment_office varchar(20) null
);

create table client_address (
    client_id uuid not null references client(client_id) on delete cascade,
    address_id uuid not null references address(address_id) on delete restrict,
    primary key (client_id, address_id)
);

-- Рестораны
create table restaurant (
    restaurant_id uuid primary key default exts.uuid_generate_v4(),
    restaurant_name varchar(100) not null,
    address_id uuid unique not null references address(address_id),
    description text not null,
    work_start time not null,
    work_end time not null,
    inn varchar(12) not null check (length(inn) in (10, 12)),
    ogrn varchar(15) not null check (length(ogrn) in (13, 15)),
    bank_account varchar(20) not null check (length(bank_account) = 20),
    rating numeric(3,2) null check (rating between 0 and 5),
    status restaurant_status not null,
    check (work_end > work_start)
);

-- Курьеры
create table courier (
    courier_id uuid primary key default exts.uuid_generate_v4(),
    last_name varchar(50) not null,
    first_name varchar(50) not null,
    middle_name varchar(50) not null,
    phone_number varchar(11) not null unique check (phone_number ~ '^[0-9]{11}$'),
    status courier_status not null,
    hire_date date not null,
    dismissal_date date null,
    coefficient numeric(3,2) not null default 0.1
        check (coefficient between 0.1 and 0.5),
    check (
        (status = 'уволен' and dismissal_date is not null and dismissal_date >= hire_date)
        or
        (status != 'уволен' and dismissal_date is null)
    )
);

-- Выплаты курьерам
create table courier_pay (
    year int not null check (year between 2000 and 2100),
    month int not null check (month between 1 and 12),
    courier_id uuid not null references courier(courier_id) on delete cascade,
    amount numeric(12,2) not null check (amount >= 0),
    coefficient_used numeric(3,2) not null check (coefficient_used between 0.1 and 0.5),
    primary key (year, month, courier_id)
);

-- Категории блюд
create table product_category (
    product_category_id uuid primary key default exts.uuid_generate_v4(),
    product_category_name varchar(100) not null
);

-- Блюда
create table product (
    product_id uuid primary key default exts.uuid_generate_v4(),
    product_name varchar(100) not null,
    product_category_id uuid not null references product_category(product_category_id),
    price numeric(10,2) not null check (price >= 0 and price <= 50000),
    restaurant_id uuid not null references restaurant(restaurant_id),
    photo_url text null,
    rating numeric(3,2) null check (rating between 0 and 5),
    status product_status not null,
    description text not null,
    unique (product_id, restaurant_id)
);

create index idx_product_restaurant on product(restaurant_id);

-- Заказы
create table "order" (
    order_id uuid primary key default exts.uuid_generate_v4(),
    courier_id uuid references courier(courier_id) not null,
    client_id uuid references client(client_id) not null,
    address_id uuid references address(address_id) not null,
    restaurant_id uuid references restaurant(restaurant_id) not null,
    order_timestamp timestamp not null,
    delivery_timestamp timestamp null,
    order_amount numeric(12,2) not null check (order_amount >= 0 and order_amount <= 1000000),
    commission numeric(12,2) not null,
    total_amount numeric(12,2) not null check (total_amount >= 1000),
    status order_status not null,
    pay_status pay_status not null,
    description text not null,

    check (round(order_amount * 0.10, 2) = commission),
    check (round(order_amount + commission, 2) = total_amount),
    check (delivery_timestamp is null or delivery_timestamp >= order_timestamp),
    check (
        (status = 'доставлен' and delivery_timestamp is not null)
        or
        (status != 'доставлен' and delivery_timestamp is null)
    ),

    foreign key (client_id, address_id)
        references client_address(client_id, address_id)
        on delete restrict,

    unique (order_id, restaurant_id),
    unique (order_id, total_amount)
);

-- Оплаты
create table payment (
    payment_id uuid primary key default exts.uuid_generate_v4(),
    order_id uuid not null,
    payment_type payment_type not null,
    amount numeric(12,2) not null check (amount >= 0),
    transaction_ref varchar(100) not null unique,
    transaction_timestamp timestamp not null,
    status payment_status not null,

    foreign key (order_id, amount)
        references "order"(order_id, total_amount)
        on delete cascade
);

create unique index uq_payment_one_success
    on payment(order_id)
    where status = 'успех';

-- Состав заказа
create table order_structure (
    order_id uuid not null,
    product_id uuid not null,
    restaurant_id uuid not null,
    quantity numeric(10,2) not null check (quantity > 0 and quantity <= 1000),
    primary key (order_id, product_id),

    foreign key (order_id, restaurant_id)
        references "order"(order_id, restaurant_id)
        on delete cascade,
    foreign key (product_id, restaurant_id)
        references product(product_id, restaurant_id)
);

-- Отзывы
create table review (
    review_id uuid primary key default exts.uuid_generate_v4(),
    client_id uuid not null references client(client_id),
    review_timestamp timestamp not null,
    entity_id uuid not null,
    entity_type entity_type not null,
    order_id uuid not null references "order"(order_id) on delete cascade,
    description text not null,
    photo_url text null,
    rating numeric(2,1) not null check (rating between 1 and 5),

    unique (order_id, entity_type, entity_id)
);
