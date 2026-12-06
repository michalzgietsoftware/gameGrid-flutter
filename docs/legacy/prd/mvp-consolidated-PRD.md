# GameGrid - MVP Specification

## Problem

Zarządzanie ligami siatkówki dla organizatorów rozgrywek.

## Funkcjonalności MVP

### Ligi

- Tworzenie lig (nazwa, sezon)
- Przeglądanie, edycja i usuwanie lig

### Drużyny

- Rejestracja drużyn z listą zawodników
- Przeglądanie, edycja i usuwanie drużyn

### Mecze

- Generowanie automatycznego terminarza (system każdy z każdym)
- Wprowadzanie wyników (per set, z małymi punktami)
- Przeglądanie, edycja i usuwanie meczów

### Tabela

- Automatyczne generowanie tabeli ligowej według zasad siatkówki

### Użytkownicy

- Rejestracja i logowanie

## Poza zakresem MVP

- System powołań sędziów
- Turnieje (system pucharowy)
- Mecze wolne/sparingi poza ligą
- System ról per liga
- Integracja z aplikacją sędziowską
- Aplikacje mobilne
- Notyfikacje email/SMS
- Statystyki indywidualne zawodników
- Integracje zewnętrzne

## Kryteria sukcesu

- Utworzenie ligi, dodanie min. 4 drużyn i wygenerowanie terminarza w <5 minut
- Poprawne obliczanie tabeli dla min. 20 rozegranych meczów
- Stabilna praca dla min. 3 jednoczesnych użytkowników
