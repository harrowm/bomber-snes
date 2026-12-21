#!/usr/bin/env python3
"""The music of Bomber as a score: the tunes of the game, the title and the short ones, as bars of notes (used by gen_sound.py).

A tune is a list of bars. A bar is 16 steps (sixteenth notes) of five parts: the lead, a harmony, the bass (each a pattern of 16
notes), the drums (a pattern of 16 bit sets: 1 kick, 2 snare, 4 hat) and the chord the arpeggio plays (four notes), with a
flag word. In a pattern a number is a MIDI note (C4 = 60), 0 holds what is sounding and 1 is a rest.

The assembler turns the notes into pitches (`NoteFreq`, a table made from a formula), and the program plays the bars, at a
tempo and in a key that move up with the level."""
import os
import sys

NAMES = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}


def note(tok):
    """'A4' -> 69, 'C#5' -> 73, 'Bb3' -> 58, '-' -> 0 (hold), '.' -> 1 (rest)"""
    if tok == '-':
        return 0
    if tok == '.':
        return 1
    n = NAMES[tok[0]]
    i = 1
    while tok[i] in '#b':
        n += 1 if tok[i] == '#' else -1
        i += 1
    return 12 * (int(tok[i:]) + 1) + n


def pat(s):
    t = s.split()
    assert len(t) == 16, (len(t), s)
    return tuple(note(x) for x in t)


def lift(p, k):
    """Up an octave where it stays in a comfortable range (the game moves the key up by as much as six semitones more)"""
    return tuple(x + k if x > 1 and x + k <= 86 else x for x in p)


# ---- chords: the bass root, and the notes the harmony and the arpeggio use -----------------------------------------------
CH = {  # name: (bass root, third, fifth, octave) the chord's notes in the middle octave
    'Am': (45, 57, 60, 64), 'F': (41, 53, 57, 60), 'C': (48, 55, 60, 64), 'G': (43, 55, 59, 62), 'Dm': (50, 57, 62, 65),
    'E': (40, 56, 59, 64), 'Em': (40, 55, 59, 64), 'Bdim': (47, 59, 62, 65), 'D': (50, 57, 62, 66), 'A': (45, 57, 61, 64),
}


def arp(c):
    r, a, b, c4 = CH[c]
    return (a + 12, b + 12, c4 + 12, b + 12)


def bass(c, kind):
    r = CH[c][0] + 12      # (an octave above the chord's root: the notes below about 100 Hz were a hum)
    o = r + 12
    f = r + 7
    if kind == 'drive':      # eighths with the octave jumping
        return (r, 0, r, 0, o, 0, r, 0, r, 0, r, 0, o, 0, f, 0)
    if kind == 'gallop':     # a gallop: the driving beat of a shoot-em-up
        return (r, 0, r, r, 0, r, o, 0, r, 0, r, r, 0, r, f, 0)
    if kind == 'half':       # half notes
        return (r, 0, 0, 0, 0, 0, 0, 0, f, 0, 0, 0, r, 0, 0, 0)
    if kind == 'pulse':      # quarter notes
        return (r, 0, 0, 0, r, 0, 0, 0, o, 0, 0, 0, r, 0, 0, 0)
    raise ValueError(kind)


def harm(c, kind='half'):
    r, a, b, c4 = CH[c]
    if kind == 'half':
        return (a, 0, 0, 0, 0, 0, 0, 0, b, 0, 0, 0, 0, 0, 0, 0)
    if kind == 'long':
        return (b, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    if kind == 'step':
        return (a, 0, 0, 0, b, 0, 0, 0, c4, 0, 0, 0, b, 0, 0, 0)
    raise ValueError(kind)


KICK, SNARE, HAT = 1, 2, 4
DRUMS = {
    'none': (0,) * 16,
    'beat': (KICK | HAT, 0, HAT, 0, SNARE | HAT, 0, HAT, 0, KICK | HAT, 0, KICK | HAT, 0, SNARE | HAT, 0, HAT, 0),
    'drive': (KICK | HAT, HAT, HAT, 0, SNARE | HAT, HAT, HAT, KICK, KICK | HAT, HAT, KICK | HAT, 0, SNARE | HAT, HAT, HAT, 0),
    'fill': (KICK | HAT, 0, HAT, 0, SNARE | HAT, 0, HAT, 0, KICK | HAT, 0, SNARE, SNARE, SNARE, SNARE | KICK, SNARE, SNARE | KICK),
    'march': (KICK, 0, 0, 0, SNARE, 0, 0, 0, KICK, 0, 0, KICK, SNARE, 0, SNARE, 0),
    'march2': (KICK | HAT, 0, HAT, 0, SNARE | HAT, 0, HAT, 0, KICK | HAT, 0, HAT, KICK, SNARE | HAT, 0, SNARE, SNARE),
    'soft': (KICK, 0, 0, 0, 0, 0, HAT, 0, KICK, 0, 0, 0, SNARE, 0, HAT, 0),
}


class Bar:
    def __init__(self, lead, harm, bass, drums, chord, arp=False):
        self.lead, self.harm, self.bass, self.drums = lead, harm, bass, drums
        self.chord, self.arp = chord, arp


def song(name, bars):
    return name, bars


# ---- the game's tune: A minor, four parts of eight bars ----------------------------------------------------------------------
LEAD_A = [
    pat("A4 - - - C5 - E5 - A5 - - - G5 - E5 -"),   # Am
    pat("F5 - - - E5 - C5 - D5 - - - C5 - A4 -"),   # F
    pat("G4 - C5 - E5 - G5 - E5 - C5 - D5 - E5 -"),  # C
    pat("D5 - - - B4 - G4 - B4 - D5 - G5 - - -"),   # G
    pat("A4 - - - C5 - E5 - A5 - - - B5 - C6 -"),   # Am
    pat("A5 - - - G5 - F5 - E5 - - - D5 - C5 -"),   # F
    pat("B4 - D5 - G5 - - - F5 - D5 - B4 - G4 -"),  # G
    pat("E5 - G#5 - B5 - - - A5 - G#5 - E5 - - ."),  # E
]
PROG_A = ['Am', 'F', 'C', 'G', 'Am', 'F', 'G', 'E']

LEAD_B = [
    pat("D5 - F5 - A5 - F5 - D5 - F5 - A5 - D6 -"),  # Dm
    pat("C6 - - - A5 - - - E5 - - - A5 - C6 -"),     # Am
    pat("C6 - A5 - F5 - A5 - C6 - A5 - F5 - C5 -"),  # F
    pat("B5 - - - G#5 - - - E5 - G#5 - B5 - - -"),   # E
    pat("D6 - - - C6 - A5 - F5 - A5 - C6 - D6 -"),   # Dm
    pat("E6 - - - D6 - C6 - G5 - - - E5 - G5 -"),    # C
    pat("D6 - B5 - G5 - B5 - D6 - B5 - G5 - D5 -"),  # G
    pat("E5 G#5 B5 E6 - - B5 - G#5 - E5 - - - - ."),  # E (a run up and down)
]
PROG_B = ['Dm', 'Am', 'F', 'E', 'Dm', 'C', 'G', 'E']


def game_tune():
    bars = []
    # A: the theme, with the gallop and the drive
    for i in range(8):
        c = PROG_A[i]
        d = DRUMS['fill'] if i == 7 else DRUMS['drive']
        bars.append(Bar(LEAD_A[i], harm(c, 'half'), bass(c, 'gallop'), d, arp(c), False))
    # A2: the theme again, the arpeggio joins in and the harmony moves
    for i in range(8):
        c = PROG_A[i]
        d = DRUMS['fill'] if i == 7 else DRUMS['drive']
        bars.append(Bar(LEAD_A[i], harm(c, 'step'), bass(c, 'gallop'), d, arp(c), True))
    # B: the bridge, higher and lighter: quarter-note bass, the arpeggio carries it
    for i in range(8):
        c = PROG_B[i]
        d = DRUMS['beat'] if i < 7 else DRUMS['fill']
        bars.append(Bar(LEAD_B[i], harm(c, 'long'), bass(c, 'pulse'), d, arp(c), True))
    # A3: the theme an octave up, everything going
    for i in range(8):
        c = PROG_A[i]
        d = DRUMS['fill'] if i == 7 else DRUMS['drive']
        bars.append(Bar(lift(LEAD_A[i], 12) if i not in (3,) else LEAD_A[i], harm(c, 'step'), bass(c, 'gallop'), d, arp(c), True))
    return bars


# ---- the title: a slow march, sixteen bars ----------------------------------------------------------------------------------------------
LEAD_T = [
    pat("A4 - - - A4 - C5 - E5 - - - D5 - C5 -"),   # Am
    pat("B4 - - - G4 - - - B4 - D5 - E5 - - -"),    # Em
    pat("F5 - - - E5 - D5 - C5 - - - D5 - F5 -"),   # Dm
    pat("E5 - - - - - G#4 - B4 - E5 - - - . ."),    # E
    pat("A4 - - - C5 - E5 - A5 - - - G5 - E5 -"),   # Am
    pat("F5 - - - A5 - - - C6 - - - A5 - F5 -"),    # F
    pat("D5 - - - F5 - A5 - G5 - - - F5 - D5 -"),   # Dm
    pat("E5 - - - D5 - C5 - B4 - - - G#4 - B4 -"),  # E
]
PROG_T = ['Am', 'Em', 'Dm', 'E', 'Am', 'F', 'Dm', 'E']


def title_tune():
    bars = []
    for rep in range(2):
        for i in range(8):
            c = PROG_T[i]
            d = DRUMS['march'] if rep == 0 else DRUMS['march2']
            if i == 7:
                d = DRUMS['fill']
            lead = LEAD_T[i] if rep == 0 else (lift(LEAD_T[i], 12) if i in (1, 5) else LEAD_T[i])
            bars.append(Bar(lead, harm(c, 'half'), bass(c, 'pulse'), d, arp(c), rep == 1))
    return bars


# ---- the short ones ------------------------------------------------------------------------------------------------------------------------------
def start_tune():     # a fanfare, and then the game's tune
    return [Bar(pat("G4 - C5 - E5 - G5 - C6 - - - - - - -"), harm('C', 'half'), bass('C', 'half'), DRUMS['none'], arp('C'), False),
            Bar(pat("C6 - - - . . . . . . . . . . . ."), harm('C', 'long'), (48, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0), DRUMS['none'], arp('C'), False)]


def extra_tune():     # a rising run
    return [Bar(pat("C5 E5 G5 C6 E6 G6 E6 C6 G5 C6 E6 G6 C7x - - -".replace('C7x', 'A6')), harm('C', 'long'), bass('C', 'pulse'), DRUMS['none'], arp('C'), True)]


def over_tune():      # a slow fall in A minor
    return [Bar(pat("A4 - - - - - - - F4 - - - - - - -"), harm('Am', 'long'), bass('Am', 'half'), DRUMS['soft'], arp('Am'), False),
            Bar(pat("D4 - - - - - - - E4 - - - - - - -"), harm('Dm', 'long'), bass('Dm', 'half'), DRUMS['soft'], arp('Dm'), False),
            Bar(pat("A3 - - - - - - - - - - - - - - -"), harm('Am', 'long'), (33,) + (0,) * 15, DRUMS['none'], arp('Am'), False)]


