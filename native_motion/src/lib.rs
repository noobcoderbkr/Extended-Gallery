use std::f64::consts::PI;

fn cycle_noise(seed: i64, cycle: i64, channel: i64) -> f64 {
    let index = seed
        .wrapping_add(cycle.wrapping_mul(131))
        .wrapping_add(channel * 977);
    (index as f64 * 12.9898).sin()
}

#[no_mangle]
pub extern "C" fn gallery_motion_abi() -> u32 {
    1
}

#[no_mangle]
pub extern "C" fn gallery_period_scale(
    seed: i64,
    cycle: i64,
    variation: f64,
    user_irregularity: f64,
) -> f64 {
    (1.0 + cycle_noise(seed, cycle, 1) * variation * user_irregularity).clamp(0.65, 1.35)
}

#[no_mangle]
pub extern "C" fn gallery_position(
    seed: i64,
    cycle: i64,
    phase: f64,
    user_irregularity: f64,
    irregularity: f64,
    rise_ratio: f64,
    stroke_width: f64,
    center: f64,
    peak_variation: f64,
) -> f64 {
    let variation = irregularity * user_irregularity;
    let seeded = (seed.rem_euclid(997) as f64 * 0.017 + phase * PI * 6.0).sin();
    let warped = (phase + seeded * variation * 0.035).rem_euclid(1.0);
    let ratio = (rise_ratio + seeded * variation * 0.025).clamp(0.25, 0.75);
    let progress = if warped < ratio {
        warped / ratio
    } else {
        1.0 - (warped - ratio) / (1.0 - ratio)
    };
    let smooth = progress * progress * (3.0 - 2.0 * progress);
    let width = (stroke_width
        * (1.0 + cycle_noise(seed, cycle, 2) * peak_variation * user_irregularity)
        * (1.0 + seeded * variation * 0.08))
        .clamp(0.2, 1.0);
    (center + (smooth - 0.5) * width).clamp(0.0, 1.0)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unmodulated_cycle_has_expected_peaks() {
        for (phase, expected) in [(0.0, 0.2), (0.25, 0.5), (0.5, 0.8), (1.0, 0.2)] {
            let result = gallery_position(17, 0, phase, 0.0, 0.28, 0.5, 0.6, 0.5, 0.24);
            assert!((result - expected).abs() < 1e-12);
        }
        assert_eq!(gallery_period_scale(17, 42, 0.22, 0.0), 1.0);
    }

    #[test]
    fn modulation_stays_bounded_across_cycles() {
        assert_ne!(
            gallery_period_scale(17, 11, 0.22, 1.0),
            gallery_period_scale(17, 12, 0.22, 1.0)
        );
        for cycle in 0..128 {
            assert!((0.65..=1.35).contains(&gallery_period_scale(17, cycle, 0.22, 1.0)));
            for step in 0..100 {
                let result =
                    gallery_position(17, cycle, step as f64 / 100.0, 1.0, 0.28, 0.38, 1.0, 0.58, 0.24);
                assert!((0.0..=1.0).contains(&result));
            }
        }
    }
}
