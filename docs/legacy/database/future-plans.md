# Plany Rozwoju Bazy Danych (Post-MVP)

Podczas planowania schematu bazy danych dla MVP podjęto kilka strategicznych decyzji o uproszczeniu architektury w celu przyspieszenia wdrożenia. Poniżej znajduje się lista potencjalnych rozszerzeń i ulepszeń, które zostały świadomie odłożone na przyszłość.

## 1. Wprowadzenie oddzielnej encji `seasons`

- **Motywacja**: Obecny, płaski model (`leagues` z polem `season_name`) jest prosty, ale uniemożliwia zarządzanie wieloma sezonami w ramach jednej, historycznej ligi (np. "Ekstraklasa"). Wprowadzenie tabeli `seasons` powiązanej z `leagues` pozwoli na prawidłowe modelowanie cyklu życia rozgrywek, historyzację danych i przenoszenie drużyn między sezonami.
- **Powód odroczenia**: Wymagania MVP koncentrują się na zarządzaniu pojedynczymi rozgrywkami, a dodatkowa abstrakcja sezonów komplikowałaby UI i logikę zapytań, opóźniając dostarczenie kluczowej funkcjonalności.

## 2. Implementacja tabel słownikowych

- **Motywacja**: Tabele słownikowe (`dictionary_definitions`, `dictionary_values`) zapewniają maksymalną elastyczność w zarządzaniu wartościami wyliczeniowymi (np. statusami meczów, typami wyników) bez konieczności modyfikacji schematu bazy danych. Wartościami można by zarządzać z poziomu panelu administracyjnego.
- **Powód odroczenia**: W MVP jedynym dynamicznym statusem jest status meczu, który ma tylko dwie, stałe wartości (`SCHEDULED`, `FINISHED`). Użycie natywnego typu `ENUM` w PostgreSQL jest w tym przypadku znacznie wydajniejsze, prostsze w implementacji i zapewnia silniejszą integralność danych na poziomie typów.

## 3. Optymalizacja widoku tabeli do `MATERIALIZED VIEW`

- **Motywacja**: Obliczanie tabeli ligowej "w locie" za pomocą standardowego `VIEW` może stać się wąskim gardłem przy dużej liczbie meczów w jednej lidze. `MATERIALIZED VIEW` przechowuje wynik zapytania fizycznie, co sprawia, że odczyt jest niemal natychmiastowy.
- **Powód odroczenia**: Implementacja widoku materializowanego wymaga dodatkowej logiki do jego odświeżania (np. za pomocą triggerów po każdej zmianie wyniku), co komplikuje operacje zapisu. Standardowy `VIEW` jest wystarczająco wydajny dla skali MVP, a optymalizację należy przeprowadzić dopiero wtedy, gdy monitoring wskaże taką potrzebę.

## 4. Pełny audyt wszystkich tabel

- **Motywacja**: Posiadanie pełnego śladu audytowego (`created_by`, `updated_by`) we wszystkich tabelach danych dostarcza szczegółowych informacji o tym, kto i kiedy dokonał każdej zmiany.
- **Powód odroczenia**: Implementacja triggerów audytowych na każdej tabeli zwiększa złożoność i narzut na operacje zapisu. Dla MVP wystarczające jest śledzenie właścicielstwa na głównych encjach (`leagues`, `profiles`), a pełny audyt można wprowadzić w przyszłości, jeśli wymagania bezpieczeństwa lub analityki będą tego wymagać.
