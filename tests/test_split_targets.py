import argparse
import unittest

from arguments import add_scene_arguments, add_training_arguments, check_arguments
from arguments.schedule import training_schedule


class SplitTargetTests(unittest.TestCase):
    def targets(self, *options):
        parser = argparse.ArgumentParser()
        add_scene_arguments(parser, training=True)
        add_training_arguments(parser)
        args = parser.parse_args(["-s", "input", *options])
        check_arguments([args])
        schedule = training_schedule(args)
        return schedule.split_targets(args, schedule.compile(args, 1.0).density_plan)

    def test_explicit_opt_in(self):
        self.assertEqual(self.targets(), {})
        with self.assertRaisesRegex(ValueError, "target_splats"):
            self.targets("--target_splats", "0")

    def test_linear_budget(self):
        targets = self.targets("--target_splats", "100000", "--densify_from_iter", "199")
        self.assertEqual(list(targets), [240, 280, 320, 360, 440, 480, 520, 560, 640, 680])
        self.assertEqual((targets[240], targets[680]), (8184, 96008))
        self.assertNotIn(600, targets)

    def test_never_skip_pruning_reset_or_resolution_transition(self):
        targets = self.targets("--target_splats", "1", "--densification_interval", "50",
                               "--res_downscale_until_iter", "400", "530")
        self.assertIn(150, targets)
        for step in (200, 250, 400, 450, 500, 550, 600, 650):
            self.assertNotIn(step, targets)


if __name__ == "__main__":
    unittest.main()
