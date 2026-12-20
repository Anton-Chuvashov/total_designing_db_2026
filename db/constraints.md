# Обоснование ограничений

## Enum-типы
Все 8 типов созданы как enum по BR-11.5:
- `restaurant_status` (BR-4.3: активен, неактивен)
- `product_status` (BR-5.5: доступно, нет_в_наличии, архив)
- `courier_status` (BR-6.2: свободен, занят, на_доставке, уволен)
- `order_status` (BR-7.7: создан, готовится, в_доставке, доставлен, отменён)
- `pay_status` (BR-7.9: ожидает, оплачен, ошибка)
- `payment_status` (BR-8.2: успех, ошибка, в_обработке)
- `payment_type` (BR-8.2: карта, наличные, безнал)
- `entity_type` (BR-9.1: блюдо, ресторан, заказ)

## 1НФ
Схема приведена к первой нормальной форме:
- реквизиты ресторана вынесены в атомарные поля `inn`, `ogrn`, `bank_account` (BR-4.5);
- ФИО курьера разбито на `last_name`, `first_name`, `middle_name` (BR-6.1).

## Ловушки

### Ловушка 1: payment — неполная сущность
В `payment` добавлены `payment_type`, `amount`, `transaction_ref`, `transaction_timestamp`, `status`, потому что BR-8.2 перечисляет эти атрибуты попытки оплаты. Тип оплаты хранится в `payment`, а не в `order`, потому что BR-8.6 относит тип к попытке (у заказа может быть несколько попыток с разными типами).

### Ловушка 2: order.address_id — принадлежность клиенту (BR-7.4)
Обеспечено составным FK `order(client_id, address_id) -> client_address(client_id, address_id)`, потому что BR-7.4 требует, чтобы адрес доставки был одним из адресов клиента. При попытке вставить чужой адрес FK отклоняет строку.

### Ловушка 3: order_structure — один ресторан в заказе (BR-7.3)
В `order_structure` добавлен `restaurant_id` и два составных FK:
- `(order_id, restaurant_id) -> "order"(order_id, restaurant_id)`
- `(product_id, restaurant_id) -> product(product_id, restaurant_id)`
Якоря — `unique(order_id, restaurant_id)` на `"order"` и `unique(product_id, restaurant_id)` на `product`. В паре FK гарантируют, что ресторан позиции совпадает и с заказом, и с блюдом (BR-7.3). Без `restaurant_id` в `order_structure` это ограничение нельзя выразить декларативно.

### Ловушка 4: review — полиморфизм (BR-9.1)
Использованы `entity_id` + `entity_type`, потому что BR-9.1 разрешает отзыв на блюдо, ресторан или заказ, а один столбец `entity_id` не может иметь FK сразу к трём таблицам. Поэтому FK на `entity_id` нет. Валидность `entity_id` и BR-9.2 (отзыв только на заказанное клиентом) обеспечивает триггер `review_validate` (`BEFORE INSERT OR UPDATE`): он проверяет, что `order_id` принадлежит `client_id`, а `entity_id` соответствует заказу/ресторану/блюду из этого заказа. Несогласованные отзывы отклоняются по замыслу.

## CHECK-ограничения
- `client.password`: `length(password) = 32` — BR-2.3, пароль хранится как MD5 (32 hex-символа).
- `client.phone_number`, `courier.phone_number`: `~ '^[0-9]{11}$'` — BR-2.1, BR-6.1, BR-11.6 (11 цифр).
- `restaurant.inn`: `length in (10, 12)`; `ogrn`: `length in (13, 15)`; `bank_account`: `length = 20` — BR-4.5, BR-11.6.
- `restaurant.rating`: `between 0 and 5` — BR-4.2.
- `restaurant.work_start, work_end`: `work_end > work_start` — BR-4.4.
- `courier.coefficient`: `between 0.1 and 0.5` — BR-6.4.
- `courier.status, dismissal_date`: `(status='уволен' and dismissal_date is not null and dismissal_date >= hire_date) or (status!='уволен' and dismissal_date is null)` — BR-6.3 (уволенный обязан иметь дату увольнения не раньше найма, работающий — без даты).
- `courier_pay.year`: `between 2000 and 2100` — BR-11.6 (техническая sanity-граница).
- `courier_pay.month`: `between 1 and 12` — BR-10.1.
- `courier_pay.amount`: `>= 0` — BR-10.4; верхнего потолка нет, потому что BR-10.2 задаёт формулу и не ограничивает сумму.
- `courier_pay.coefficient_used`: `between 0.1 and 0.5` — BR-6.4.
- `product.price`: `>= 0 and <= 50000` — BR-5.3, BR-11.6 (sanity-граница от абсурда вроде 8 000 000).
- `product.rating`: `between 0 and 5` — BR-5.4.
- `order.order_amount`: `>= 0 and <= 1000000` — BR-11.6 (sanity-граница).
- `order.total_amount`: `>= 1000` — BR-1.8, BR-7.11.
- `order.commission`: `round(order_amount * 0.10, 2) = commission` — BR-1.4, BR-7.10.
- `order.total_amount = order_amount + commission` — BR-7.10.
- `order.delivery_timestamp >= order_timestamp` (если не NULL) — BR-7.13.
- `order.status, delivery_timestamp`: `(status='доставлен' and delivery_timestamp is not null) or (status!='доставлен' and delivery_timestamp is null)` — BR-7.12.
- `payment.amount`: `>= 0` — BR-8.2; равенство `total_amount` заказа обеспечивается составным FK (BR-8.4).
- `order_structure.quantity`: `> 0 and <= 1000` — BR-7.15, BR-11.6.
- `review.rating`: `between 1 and 5` — BR-9.4.
- `order.description`: `not null` — BR-11.3 (NULL разрешён только в перечисленных случаях, описания заказа там нет).

## UNIQUE-ограничения и PK связей
- `client.login`, `client.phone_number` — BR-2.2 (уникальность).
- `restaurant.address_id` — BR-3.3 (два ресторана не делят адрес).
- `payment.transaction_ref` — BR-8.3 (внешний ID транзакции уникален; переименован из `_id`, т.к. это строка, а не uuid).
- частичный уникальный индекс `uq_payment_one_success` на `payment(order_id) where status='успех'` — BR-8.1 (не более одной успешной попытки на заказ).
- PK `client_address(client_id, address_id)` — BR-2.5 (один адрес у клиента не дублируется).
- PK `order_structure(order_id, product_id)` — BR-7.16 (одно блюдо не повторяется в заказе).
- PK `courier_pay(year, month, courier_id)` — BR-10.3 (одна запись на курьера и месяц).
- `review(order_id, entity_type, entity_id)` — BR-9.5 (не более одного отзыва на объект в рамках заказа).
- `product(product_id, restaurant_id)` и `order(order_id, restaurant_id)` — якоря для составных FK по BR-7.3.
- `order(order_id, total_amount)` — якорь для составного FK из `payment` по BR-8.4.

## FK-ограничения
- `client_address -> client/address` — BR-2.4.
- `restaurant -> address` — BR-3.3.
- `courier_pay -> courier` — BR-10.2.
- `product -> product_category/restaurant` — BR-5.1.
- `order -> courier/client/restaurant/address` — BR-7.2, BR-7.5.
- `order(client_id, address_id) -> client_address` — BR-7.4.
- `payment(order_id, amount) -> order(order_id, total_amount)` — BR-8.4.
- `order_structure` составные FK — BR-7.3.
- `review -> client/order` — BR-9.2.

## NULL (осознанно разрешено)
- `address.apartment_office` — BR-3.2.
- `courier.dismissal_date` — BR-6.3.
- `order.delivery_timestamp` — BR-7.12.
- `product.photo_url`, `review.photo_url` — BR-5.6, BR-9.3.
- `product.rating`, `restaurant.rating` — BR-9.7 (NULL, если отзывов нет).

## DEFAULT
- Все `*_id`: `default exts.uuid_generate_v4()` — BR-11.1, BR-13.3.
- `courier.coefficient`: `default 0.1` — BR-6.5.

## Нормализация (3НФ)
Все таблицы приведены к 3НФ: неключевые атрибуты зависят от полного PK, транзитивных зависимостей нет.

Осознанные решения:
- `order_structure.restaurant_id` — осознанная контролируемая денормализация (частичная зависимость от PK) ради декларативного составного FK по BR-7.3 без триггеров.
- `order.commission`, `order.total_amount` — вычисляемые поля с CHECK (BR-7.10).
- `product.rating`, `restaurant.rating` — агрегаты, поддерживаются триггером `rating_change` (BR-9.6).
- `review.entity_id + entity_type` — полиморфизм, валидность через `review_validate` (BR-9.1, BR-9.2).
