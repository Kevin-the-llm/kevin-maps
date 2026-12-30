"""Finds the word somebody meant when they mistyped one."""


def edit_distance(first, second):
    """Counts the typos between two words. Swapped neighbors count as one."""
    before_previous = []
    previous = list(range(len(second) + 1))
    for row, first_letter in enumerate(first, start=1):
        current = [row]
        for column, second_letter in enumerate(second, start=1):
            change_cost = 0 if first_letter == second_letter else 1
            best = min(previous[column] + 1, current[column - 1] + 1, previous[column - 1] + change_cost)
            is_swap = (
                row > 1
                and column > 1
                and first_letter == second[column - 2]
                and first[row - 2] == second_letter
            )
            if is_swap:
                best = min(best, before_previous[column - 2] + 1)
            current.append(best)
        before_previous = previous
        previous = current
    return previous[-1]


def typos_allowed(word):
    """Short words get no typos: too many other words are close to them."""
    if len(word) < 4 or not word.isalpha():
        return 0
    if len(word) < 8:
        return 1
    return 2


def closest_word(connection, word):
    """Returns the known word closest to a misspelled one, or None."""
    allowed = typos_allowed(word)
    if allowed == 0:
        return None
    rows = connection.execute(
        "SELECT word, uses FROM spellings WHERE first_letter = ? AND length BETWEEN ? AND ? AND uses > 2",
        (word[0], len(word) - allowed, len(word) + allowed),
    )
    best_word = None
    best_rank = None
    for known_word, uses in rows:
        distance = edit_distance(word, known_word)
        if distance > allowed:
            continue
        rank = (distance, -uses)
        if best_rank is None or rank < best_rank:
            best_word = known_word
            best_rank = rank
    return best_word
