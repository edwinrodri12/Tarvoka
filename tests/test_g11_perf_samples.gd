extends SceneTree

const Samples = preload("res://scripts/ui/G11PerfSamples.gd")

func _initialize() -> void:
    var collector := Samples.new()
    collector.begin(2,20)
    collector.record(0,999,999)
    collector.record(10000,999,999)
    assert(collector.count()==0 and collector.summary().is_empty())
    var clock := 10000
    for i in range(20):
        clock += 100000 if i==19 else 10000
        collector.record(clock,i+1,100+i)
    assert(collector.complete() and not collector.active())
    var report := collector.summary()
    assert(report["samples"]==20 and report["elapsed_usec"]==290000)
    assert(is_equal_approx(report["fps_mean"],20.0/0.29))
    assert(is_equal_approx(report["frame_mean_ms"],14.5))
    assert(report["frame_p95_ms"]==10.0 and report["frame_p99_ms"]==100.0 and report["frame_max_ms"]==100.0)
    assert(report["draw_calls_mean"]==10.5 and report["memory_static_peak_bytes"]==119)
    report["frame_intervals_usec"][0]=999
    assert(collector.summary()["frame_intervals_usec"][0]==10000)
    collector.record(clock+10000,0,0)
    assert(collector.count()==20)

    # Focus loss / pause invalidates the entire partial measurement.
    collector.begin(1,3)
    collector.record(100,1,10)
    collector.record(110,1,10)
    collector.invalidate()
    collector.record(120,1,10)
    collector.record(130,1,10)
    assert(not collector.complete() and collector.summary().is_empty())
    collector.begin(1,3)
    for stamp in [100,110,120,130]:
        collector.record(stamp,0,0)
    assert(collector.complete() and collector.summary()["elapsed_usec"]==30)
    # Invalid configurations and nonmonotonic times cannot be certified.
    for pair in [[0,3],[1,1],[1,3601]]:
        collector.begin(pair[0],pair[1])
        assert(not collector.active() and collector.summary().is_empty())
    for bad in [[100,1,1],[99,1,1],[110,-1,1],[110,1,-1]]:
        collector.begin(1,2)
        collector.record(100,1,1)
        collector.record(bad[0],bad[1],bad[2])
        assert(not collector.active() and collector.summary().is_empty())
    print("PASS G11 monotonic samples: warmup, mean, P95/P99, stall, bounds, reset and interruption")
    quit(0)
