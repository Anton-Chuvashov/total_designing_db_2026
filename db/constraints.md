# Обоснование ограничений

## Enum-типы

Все 8 типов созданы как `enum` — потому что BR-11.5 запрещает использовать `varchar` со строками для перечислимых значений:

| Тип | Значения | BR |
|---|---|---|
| restaurant_status | 'активен', 'неактивен' | BR-4.3 |
| product_status | 'доступно', 'нет_в_наличии', 'архив' | BR-5.5 |
| courier_status | 'свободен', 'занят', 'на_доставке', 'уволен' | BR-6.2 |
| order_status | 'создан', 'готовится', 'в_доставке', 'доставлен', 'отменён' | BR-7.7 |
| pay_status | 'ожидает', 'оплачен', 'ошибка' | BR-7.9 |
| payment_status | 'успех', 'ошибка', 'в_обработке' | BR-8.2 |
| payment_type | 'карта', 'наличные', 'безнал' | BR-8.2 |
| entity_type | 'блюдо', 'ресторан', 'заказ' | BR-9.1 |

## 1НФ

Схема приведена к первой нормальной форме:
- реквизиты ресторана вынесены в атомарные столбцы `inn`, `ogrn`, `bank_account` — потому что BR-4.5 требует хранить реквизиты, а хранение нескольких значений в одном поле нарушает 1НФ;
- ФИО курьера разбито на `last_name`, `first_name`, `middle_name` — потому что BR-6.1 задаёт ФИО как атрибут курьера, а в 1НФ составное значение должно быть атомарным.

## Ловушки

### Ловушка 1: `payment` — неполная сущность
В `payment` добавлены `payment_type`, `amount`, `transaction_ref`, `transaction_timestamp`, `status` — потому что BR-8.2 требует хранить у попытки оплаты тип, сумму, идентификатор транзакции, дату/время и статус. Тип оплаты хранится в `payment`, а не в `order`, потому что BR-8.6 относит тип оплаты к попытке (у заказа может быть несколько попыток с разными типами).

### Ловушка 2: `order.address_id` — принадлежность клиенту (BR-7.4)
Обеспечено составным FK `order(client_id, address_id) -> client_address(client_id, address_id)` — потому что BR-7.4 требует, чтобы адрес доставки был одним из адресов оформляющего заказ клиента. При попытке вставить чужой адрес СУБД отклоняет строку по FK.

### Ловушка 3: `order_structure` — один ресторан в заказе (BR-7.3)
В `order_structure` добавлен `restaurant_id` и два составных FK:
- `(order_id, restaurant_id) -> "order"(order_id, restaurant_id)`
- `(product_id, restaurant_id) -> product(product_id, restaurant_id)`

Якоря для FK — `unique(order_id, restaurant_id)` на `"order"` и `unique(product_id, restaurant_id)` на `product`. В паре FK гарантируют, что ресторан позиции совпадает и с рестораном заказа, и с рестораном блюда — потому что BR-7.3 запрещает смешивать блюда разных ресторанов в одном заказе. Без `restaurant_id` в `order_structure` это ограничение нельзя выразить декларативно.

### Ловушка 4: `review` — полиморфизм (BR-9.1)
Использованы `entity_id` + `entity_type` — потому что BR-9.1 разрешает отзыв на блюдо, ресторан или заказ, а один столбец `entity_id` не может иметь FK сразу к трём таблицам. Поэтому FK на `entity_id` нет. Валидность `entity_id` и BR-9.2 (отзыв только на заказанное клиентом) обеспечивает триггер `review_validate` (`BEFORE INSERT OR UPDATE`): проверяет владельца заказа и принадлежность `entity_id` заказу/ресторану/составу заказа. Несогласованные отзывы отклоняются по замыслу.

## CHECK-ограничения

| Таблица | Столбец | Условие | BR | Обоснование |
|---|---|---|---|---|
| client | password | `length(password) = 32` | BR-2.3 | Пароль хранится как MD5-хэш (32 hex-символа) |
| client, courier | phone_number | `~ '^[0-9]{11}$'` | BR-2.1, BR-6.1, BR-11.6 | Телефон должен состоять ровно из 11 цифр |
| restaurant | inn | `length(inn) in (10, 12)` | BR-4.5, BR-11.6 | ИНН юридического лица (10 цифр) или ИП (12 цифр) |
| restaurant | ogrn | `length(ogrn) in (13, 15)` | BR-4.5, BR-11.6 | ОГРН (13 цифр) или ОГРНИП (15 цифр) |
| restaurant | bank_account | `length(bank_account) = 20` | BR-4.5, BR-11.6 | Расчётный счёт состоит из 20 цифр |
| restaurant | rating | `between 0 and 5` | BR-4.2 | Рейтинг ресторана задан в диапазоне от 0 до 5 |
| restaurant | work_start, work_end | `work_end > work_start` | BR-4.4 | Время закрытия должно быть позже времени открытия |
| courier | coefficient | `between 0.1 and 0.5` | BR-6.4 | Коэффициент курьера ограничен диапазоном от 0.1 до 0.5 |
| courier | status, dismissal_date | `(status = 'уволен' and dismissal_date is not null and dismissal_date >= hire_date) or (status != 'уволен' and dismissal_date is null)` | BR-6.3 | Уволенный курьер обязан иметь дату увольнения не раньше даты найма; у работающего даты увольнения быть не должно |
| courier_pay | year | `between 2000 and 2100` | BR-11.6 | Диапазон допустимых календарных лет для выплат; исключает некорректные даты |
| courier_pay | month | `between 1 and 12` | BR-10.1 | Месяц выплаты находится в стандартном диапазоне 1–12 |
| courier_pay | amount | `amount >= 0` | BR-10.4 | Сумма зарплаты неотрицательна. Верхний предел намеренно не задан: по BR-10.2 зарплата равна `coefficient_used × Σ commission` и не ограничена сверху — курьер получает заработанное полностью |
| courier_pay | coefficient_used | `between 0.1 and 0.5` | BR-6.4 | Применённый коэффициент соответствует диапазону BR-6.4 |
| product | price | `price >= 0 and price <= 50000` | BR-5.3, BR-11.6 | Цена неотрицательна (BR-5.3); верхняя граница 50 000 ₽ выбрана по BR-11.6 как разумный предел стоимости одной позиции меню, включая премиальные и банкетные блюда |
| product | rating | `between 0 and 5` | BR-5.4 | Рейтинг блюда задан в диапазоне от 0 до 5 |
| "order" | order_amount | `order_amount >= 0 and order_amount <= 1000000` | BR-11.6 | Сумма без комиссии неотрицательна; верхняя граница 1 000 000 ₽ выбрана по BR-11.6 как разумный предел стоимости одного заказа (крупный банкет) |
| "order" | total_amount | `total_amount >= 1000` | BR-1.8, BR-7.11 | Минимальная сумма заказа — 1000 ₽ |
| "order" | order_amount, commission | `round(order_amount * 0.10, 2) = commission` | BR-1.4, BR-7.10 | Комиссия сервиса составляет фиксированные 10% от суммы без комиссии |
| "order" | order_amount, commission, total_amount | `round(order_amount + commission, 2) = total_amount` | BR-7.10 | Общая сумма равна сумме без комиссии плюс комиссия |
| "order" | order_timestamp, delivery_timestamp | `delivery_timestamp is null or delivery_timestamp >= order_timestamp` | BR-7.13 | Время окончания доставки не может быть раньше времени создания заказа |
| "order" | status, delivery_timestamp | `(status = 'доставлен' and delivery_timestamp is not null) or (status != 'доставлен' and delivery_timestamp is null)` | BR-7.12 | Время окончания доставки заполняется только у доставленного заказа |
| payment | amount | `amount >= 0` | BR-8.2, BR-8.4 | Сумма попытки неотрицательна; равенство `total_amount` заказа обеспечивается составным FK |
| order_structure | quantity | `quantity > 0 and quantity <= 1000` | BR-7.15, BR-11.6 | Количество должно быть положительным (BR-7.15); верхняя граница 1000 выбрана по BR-11.6 как разумный предел объёма одной позиции |
| review | rating | `between 1 and 5` | BR-9.4 | Рейтинг отзыва задан в диапазоне от 1 до 5 |

## UNIQUE-ограничения и PK связей

| Таблица | Столбцы | BR | Обоснование |
|---|---|---|---|
| client | login | BR-2.2 | Логин клиента должен быть уникальным |
| client | phone_number | BR-2.2 | Телефон клиента должен быть уникальным |
| restaurant | address_id | BR-3.3 | Два разных ресторана не могут находиться по одному адресу |
| payment | transaction_ref | BR-8.3 | Внешний идентификатор финансовой транзакции уникален (переименован из `transaction_id`, так как это строка, а не UUID) |
| payment (частичный, `where status = 'успех'`) | order_id | BR-8.1 | Не более одной успешной попытки на заказ; обеспечено индексом `uq_payment_one_success` |
| client_address | (client_id, address_id) — PK | BR-2.5 | Один и тот же адрес нельзя привязать к одному клиенту дважды |
| order_structure | (order_id, product_id) — PK | BR-7.16 | Одно и то же блюдо не может встречаться в заказе дважды |
| courier_pay | (year, month, courier_id) — PK | BR-10.3 | За один месяц у одного курьера ровно одна запись выплаты |
| review | (order_id, entity_type, entity_id) | BR-9.5 | В рамках одного заказа не более одного отзыва на каждый объект |
| product | (product_id, restaurant_id) | BR-7.3 | Якорь для составного FK из `order_structure`; гарантирует однозначность пары «блюдо — ресторан» |
| "order" | (order_id, restaurant_id) | BR-7.3 | Якорь для составного FK из `order_structure`; связывает позиции с рестораном заказа |
| "order" | (order_id, total_amount) | BR-8.4 | Якорь для составного FK из `payment`; гарантирует равенство суммы оплаты общей сумме заказа |

## FK-ограничения

| Таблица | Столбцы | → Таблица | BR | Обоснование |
|---|---|---|---|---|
| client_address | client_id | client | BR-2.4 | Адрес привязан к существующему клиенту |
| client_address | address_id | address | BR-2.4 | Привязка к существующему физическому адресу |
| restaurant | address_id | address | BR-3.3 | У ресторана ровно один адрес |
| courier_pay | courier_id | courier | BR-10.2 | Выплата принадлежит существующему курьеру |
| product | product_category_id | product_category | BR-5.1 | Блюдо принадлежит существующей категории |
| product | restaurant_id | restaurant | BR-5.1 | Блюдо принадлежит существующему ресторану |
| "order" | courier_id | courier | BR-7.5 | Доставку выполняет существующий курьер |
| "order" | client_id | client | BR-7.2 | Заказ оформлен существующим клиентом |
| "order" | restaurant_id | restaurant | BR-7.2 | Заказ привязан к существующему ресторану |
| "order" | address_id | address | BR-7.4 | Адрес доставки существует |
| "order" | (client_id, address_id) | client_address(client_id, address_id) | BR-7.4 | Адрес доставки принадлежит именно этому клиенту |
| payment | (order_id, amount) | "order"(order_id, total_amount) | BR-8.4 | Сумма попытки оплаты равна общей сумме заказа |
| order_structure | (order_id, restaurant_id) | "order"(order_id, restaurant_id) | BR-7.3 | Ресторан позиции совпадает с рестораном заказа |
| order_structure | (product_id, restaurant_id) | product(product_id, restaurant_id) | BR-7.3 | Ресторан позиции совпадает с рестораном блюда |
| review | client_id | client | BR-9.2 | Автор отзыва — существующий клиент |
| review | order_id | "order" | BR-9.2 | Отзыв привязан к конкретному заказу клиента |

## NOT NULL (бизнес-обязательные)

По BR-11.3 пустые значения допускаются только в явно перечисленных случаях. Все остальные атрибуты, перечисленные в BR-2.1, BR-4.1, BR-4.5, BR-5.1, BR-5.2, BR-6.1, BR-7.2, BR-7.10, BR-7.14, BR-7.15, BR-8.2, BR-9.2, BR-9.3, объявлены `not null`. В частности, `order.description` также `not null` по BR-11.3, так как описания заказа нет в списке исключений.

## NULL (осознанно разрешено)

| Таблица | Столбец | BR | Почему NULL |
|---|---|---|---|
| address | apartment_office | BR-3.2 | Квартира/офис необязательна (частные дома, отдельные входы) |
| courier | dismissal_date | BR-6.3 | У работающего курьера даты увольнения нет |
| "order" | delivery_timestamp | BR-7.12 | Заполняется только при получении статуса «доставлен» |
| product | photo_url | BR-5.6 | Фотография блюда необязательна |
| product | rating | BR-9.7 | NULL, если отзывов на блюдо ещё нет |
| restaurant | rating | BR-9.7 | NULL, если отзывов на ресторан ещё нет |
| review | photo_url | BR-9.3 | Фотография в отзыве необязательна |

## DEFAULT и GENERATED

| Таблица | Столбец | Что | Обоснование |
|---|---|---|---|
| Все таблицы | `*_id` | `default exts.uuid_generate_v4()` | BR-11.1 и BR-13.3 требуют генерацию UUID на сервере через `exts` |
| courier | coefficient | `default 0.1` | BR-6.5 задаёт изначальный коэффициент нового курьера 0.1 |

Поля `order.commission` и `order.total_amount` сделаны обычными `numeric` с CHECK-формулами, а не `GENERATED ALWAYS AS`: в генераторе заказ сначала создаётся с `order_id`, затем добавляются строки `order_structure`, и только после этого вычисляются итоговые суммы. CHECK-ограничения при этом гарантируют BR-1.4 и BR-7.10 на уровне БД.

## Нормализация (3НФ)

Все таблицы приведены к 3НФ: неключевые атрибуты зависят от полного PK (2НФ), транзитивных зависимостей нет (3НФ).

Осознанные проектные решения:
- `order_structure.restaurant_id` — контролируемая денормализация (частичная зависимость от PK) ради декларативного составного FK, обеспечивающего BR-7.3 без триггеров;
- `order.commission`, `order.total_amount` — вычисляемые поля для ускорения отчётов с контролем через CHECK (BR-7.10);
- `product.rating`, `restaurant.rating` — агрегированные рейтинги, поддерживаются триггером `rating_change` (BR-9.6);
- `review.entity_id` + `entity_type` — полиморфная связь, не нарушает 3НФ, валидность проверяется триггером `review_validate` (BR-9.1, BR-9.2).
