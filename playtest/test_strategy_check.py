import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))


class StrategyCheckTests(unittest.TestCase):
    def test_forecast_error_against_first_hunger_zero(self):
        with tempfile.TemporaryDirectory() as run:
            w = os.path.join(run, "dev")
            os.makedirs(w)
            with open(os.path.join(w, "Master.log"), "w") as f:
                f.write("[00:01:00]: [Wickerbot] STRATEGY day 3 autumn(10 left) | buffer food=2 fuel=- sanity=- cold=- heat=- | forecast food=9 fuel=- sanity=- cold=13 heat=- | early food=7 fuel=- sanity=- cold=13 heat=- | forage=40/d\n")
            with open(os.path.join(w, "samples.jsonl"), "w") as f:
                for day, hunger in [(3, 90), (8, 20), (10, 0), (11, 0)]:
                    f.write(json.dumps({"resident": True, "day": day, "hunger": hunger, "sanity": 200,
                                        "temperature": 20, "prefab": "wickerbottom"}) + "\n")
            out = subprocess.run([sys.executable, os.path.join(HERE, "strategy_check.py"), run],
                                 capture_output=True, text=True, check=True).stdout
            self.assertIn("actual first day: food=10", out)
            self.assertIn("food   n=1  mean|err|=1.0  within±2=1  bias=-1.0", out)
            self.assertIn("early n=1  late=0  mean warning=3.0 days", out)

    def test_three_dark_night_samples_are_the_fuel_outcome(self):
        with tempfile.TemporaryDirectory() as run:
            w = os.path.join(run, "dev")
            os.makedirs(w)
            with open(os.path.join(w, "Master.log"), "w") as f:
                f.write("[Wickerbot] STRATEGY day 2 autumn(10 left) | buffer food=- fuel=1 sanity=- cold=- heat=- | forecast food=- fuel=6 sanity=- cold=- heat=- |\n")
            rows = [(4, "night", False), (4, "night", True), (5, "night", False), (5, "night", False), (5, "night", False)]
            with open(os.path.join(w, "samples.jsonl"), "w") as f:
                for day, phase, lit in rows:
                    f.write(json.dumps({"resident": True, "day": day, "phase": phase, "in_light": lit,
                                        "hunger": 100, "sanity": 200, "temperature": 20}) + "\n")
            out = subprocess.run([sys.executable, os.path.join(HERE, "strategy_check.py"), run],
                                 capture_output=True, text=True, check=True).stdout
            self.assertIn("fuel=5", out)
            self.assertIn("fuel   n=1  mean|err|=1.0", out)


if __name__ == "__main__":
    unittest.main()
