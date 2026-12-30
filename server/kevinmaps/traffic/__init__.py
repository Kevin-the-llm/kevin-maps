"""What happens on the roads: closures, crashes and roadwork.

fetcher.py downloads it for the whole state on a fixed schedule, in a pod of its
own that never sees a trip. The API asks that pod, and not the internet.
"""
