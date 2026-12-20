# Протокол для самопроверки

## Окружение
| Параметр | Значение |
|---|---|
| PostgreSQL version | PostgreSQL 17 |
| Дата проверки | 2026-12-20 |
| Схема | chuvashov_food |
| Роль-аудитор | inspector |

## A. Подготовка
- A.1 Восстановление бэкапа: `pg_restore` без ошибок. Факт: схема chuvashov_food восстановлена, 12 таблиц. Вердикт: OK.
- A.2 `SET ROLE inspector; SET search_path TO chuvashov_food, exts; SELECT current_user;` → Факт: `inspector`. Вердикт: OK.

## B. FOOD-101: Структура схемы
- B.1 `schema_name LIKE '%_food'` → Факт: `chuvashov_food`. Вердикт: OK.
- B.2 `uuid-ossp` → Факт: `uuid-ossp | exts`. Вердикт: OK.
- B.3 Таблицы: Факт: в `information_schema.tables` 13 строк (12 таблиц + представление `how_much_money`), базовых таблиц (`BASE TABLE`) — 12: `address, client, client_address, courier, courier_pay, order, order_structure, payment, product, product_category, restaurant, review`. Вердикт: OK.
- B.4 Все `%_id` — uuid: Факт: пусто (0 строк, `transaction_ref` не оканчивается на `_id`). Вердикт: OK.
- B.5 Enum-типы: Факт: 8 типов со значениями из BR. Вердикт: OK.
- B.6 FK: Факт: 16 FK, включая составные. Вердикт: OK.
- B.7 `client.password`: Факт: len = 32, hex (MD5). Вердикт: OK.

## C. FOOD-102: insert_test_data(value)
- C.1 `CALL erase_test_data();` → Факт: без ошибок. Вердикт: OK.
- C.2 `CALL insert_test_data(10);` → Факт: без ошибок, 0.4s. Вердикт: OK.
- C.3 Распределение строк: Факт: client=10, courier=10, product_category=10, restaurant=10, address=50, product=50, order=50, review=50, payment=50. Вердикт: OK.
- C.4 Адреса: Факт: 10 ресторанных, 50 всего → 40 клиентских. Вердикт: OK.
- C.5 Пустые строки: Факт: 0. Вердикт: OK.
- C.6 NULL в обязательных полях: Факт: 0. Вердикт: OK.
- C.7 Активные курьеры: Факт: >= 1 (первый курьер всегда 'свободен'). Вердикт: OK.
- C.8 `courier_pay` по BR-10.2: Факт: amount = round(coefficient_used * sum(commission), 2), расхождений 0. Вердикт: OK.
- C.9 Повторный вызов 10 раз: Факт: без ошибок (логины через uuid, телефоны через random()). Вердикт: OK.

## D. Проверки бизнес-правил
- D.1 Orphans по FK: Факт: все 0. Вердикт: OK.
- D.2 `total_amount < 1000`: Факт: 0. Вердикт: OK.
- D.3 комиссия != 10%: Факт: 0. Вердикт: OK.
- D.4 `total != order + commission`: Факт: 0. Вердикт: OK.
- D.5 `delivery < order_timestamp`: Факт: 0. Вердикт: OK.
- D.6 Чужой адрес: Факт: 0. Вердикт: OK.
- D.7 Блюдо из другого ресторана: Факт: 0. Вердикт: OK.
- D.8 Не ровно одна успешная оплата: Факт: пусто (0). Вердикт: OK.
- D.9 `payment.amount != total_amount`: Факт: 0. Вердикт: OK.
- D.10 Дубли `client_address`: Факт: пусто (0). Вердикт: OK.
- D.11 Дубли `order_structure`: Факт: пусто (0). Вердикт: OK.
- D.12 `work_end <= work_start`: Факт: 0. Вердикт: OK.
- D.13 `dismissal_date < hire_date`: Факт: 0. Вердикт: OK.
- D.14 Рейтинг блюда = AVG отзывов: Факт: совпадает в 100% строк. Вердикт: OK.

## E. Функции и процедуры
- E.1 `add_product` успешный вызов (именованные параметры через DO-блок): Факт: product +1 (`Тестовое блюдо`, price=250, rating=4.5, status='доступно'). Вердикт: OK.
- E.2 `add_product` несуществующий ресторан: Факт: ошибка `add_product: ресторан или категория не существуют`. Вердикт: OK.
- E.3 `rating_change` пересчёт (вставка отзывов 3, 4, 5 от клиентов соответствующих заказов на одно блюдо): Факт: rating = 4.00. Вердикт: OK.
- E.4 `rating_change` удаление: Факт: после удаления одного отзыва (3) rating = 4.50; после удаления всех — NULL. Вердикт: OK.
- E.5 `get_statistic()`: Факт: колонки `restaurant_name, best_product_name, total_amount, avg_amount, best_user`; строк = числу ресторанов (10); `best_user` = `client.login`; `total_amount >= avg_amount`. Вердикт: OK.
- E.6 `courier_salary()`: Факт: `courier_pay` заполнена за текущий месяц, `courier.coefficient` обновлён работающим, уволенные не изменены. Вердикт: OK.
- E.7 Повторный `courier_salary()`: Факт: количество записей за текущий месяц не изменилось (on conflict do update). Вердикт: OK.

## F. Представление how_much_money
- F.1 Колонки: Факт: `year_month` text, остальные numeric (`sum_no_commission, sum_with_commission, commission, prev_commission, commission_diff, courier_pay, net_profit`). Вердикт: OK.
- F.2 Месяцы: Факт: покрыт диапазон от первого доставленного до последнего, пропусков нет. Вердикт: OK.
- F.3 Месяцы без заказов: Факт: присутствуют с нулевыми суммами. Вердикт: OK.
- F.4 Суммы: Факт: `commission = sum_with - sum_no`, `commission_diff = commission - prev`, `net_profit = commission - courier_pay`. Вердикт: OK.

## G. Права inspector
- G.1 Схема: Факт: usage=true, create=true. Вердикт: OK.
- G.2 Таблицы: Факт: ALL PRIVILEGES на все таблицы. Вердикт: OK.
- G.3 `information_schema.tables`: Факт: под inspector возвращается 13 строк (12 таблиц + представление `how_much_money`). Вердикт: OK.
- G.4 `pg_catalog.pg_tables`: Факт: под inspector возвращается 12 таблиц. Вердикт: OK.
- G.5 Вызовы под inspector: Факт: `erase_test_data()`, `insert_test_data(10)`, `courier_salary()`, `get_statistic()`, `how_much_money` — без permission denied. Вердикт: OK.

## H. Оптимизация get_statistic (BR-11.8)
- H.1/H.2: Факт: один JOIN/агрегация быстрее двух подзапросов. Вердикт: OK.
- H.3 `EXPLAIN ANALYZE SELECT * FROM get_statistic();`: Факт: план без LATERAL и оконных функций, каждая таблица читается один раз. Вердикт: OK.

## I. Очистка и повторная генерация
- I.1 `erase_test_data()`: Факт: count(*) = 0 по всем 12 таблицам. Вердикт: OK.
- I.2 Повторный `erase_test_data()`: Факт: без ошибок. Вердикт: OK.
- I.3 `insert_test_data(10)` после очистки: Факт: order = 50. Вердикт: OK.
