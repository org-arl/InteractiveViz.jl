using InteractiveViz
using InteractiveViz: Samples1D, Samples2D, Function1D, Function2D, Point2fSet, sample, limits
using Makie
using Test

struct CountingSource <: InteractiveViz.Continuous1D
  calls::Base.RefValue{Int}
end

function InteractiveViz.sample(data::CountingSource, xrange, yrange)
  data.calls[] += 1
  Samples1D(xrange, zeros(length(xrange)))
end

InteractiveViz.limits(::CountingSource) = (0.0, 100.0, nothing, nothing)

eventually(f) = timedwait(f, 10.0) === :ok
settle() = sleep(5 * InteractiveViz.REDRAW_INTERVAL)
xspan(points) = extrema(first, points)
within(span, lo, hi; margin=0.05 * (hi - lo)) = lo - margin ≤ span[1] && span[2] ≤ hi + margin

@testset "InteractiveViz" begin

  @testset "pooling and interpolation" begin
    @test InteractiveViz.extreme([3, 1, 2]) == (1, 3)
    @test InteractiveViz.nearest(1:10, 11:20, 3.2) == 13
    @test InteractiveViz.nearest(1:10, 11:20, 42) === missing
    @test InteractiveViz.nearest([1, 2, 4], [10, 20, 40], 3.8) == 40
    @test InteractiveViz.linear(1:10, 11.0:20.0, 2.5) == 12.5
    @test InteractiveViz.linear(1:10, 11.0:20.0, 0.5) === missing
  end

  @testset "Samples1D" begin
    @test_throws ArgumentError Samples1D(1:3, zeros(4))
    y = zeros(1_000_000)
    y[123_457] = 1.0
    y[654_321] = -1.0
    data = Samples1D(eachindex(y), y)
    @test limits(data) == (1, 1_000_000, nothing, nothing)
    zoomed_out = sample(data, range(1, 1_000_000; length=500), nothing)
    @test length(zoomed_out.x) == length(zoomed_out.y) == 1000
    @test extrema(zoomed_out.y) == (-1.0, 1.0)
    @test zoomed_out.x[argmax(zoomed_out.y)] ≈ 123_457 atol=2004
    @test issorted(zoomed_out.x)
    ramp = Samples1D(1:10, collect(1.0:10.0))
    zoomed_in = sample(ramp, range(2, 3; length=11), nothing)
    @test zoomed_in.y ≈ zoomed_in.x
    beyond = sample(ramp, range(-5, 20; length=26), nothing)
    @test within(extrema(beyond.x), 1, 10; margin=0)
    @test beyond.y ≈ beyond.x
    @test isempty(sample(ramp, range(20, 30; length=11), nothing).x)
  end

  @testset "Samples2D" begin
    @test_throws ArgumentError Samples2D(1:3, 1:3, zeros(3, 4))
    z = zeros(1000, 2000)
    z[300, 1400] = 5.0
    data = Samples2D(range(0, 1; length=1000), range(0, 2; length=2000), z)
    @test limits(data) == (0.0, 1.0, 0.0, 2.0)
    zoomed_out = sample(data, range(0, 1; length=50), range(0, 2; length=40))
    @test size(zoomed_out.z) == (length(zoomed_out.x), length(zoomed_out.y))
    @test length(zoomed_out.x) ≤ 51 && length(zoomed_out.y) ≤ 41
    @test maximum(zoomed_out.z) == 5.0
    i, j = Tuple(argmax(zoomed_out.z))
    @test zoomed_out.x[i] ≈ data.x[300] atol=step(zoomed_out.x)
    @test zoomed_out.y[j] ≈ data.y[1400] atol=step(zoomed_out.y)
    elsewhere = sample(data, range(0.5, 0.6; length=50), range(0.5, 0.6; length=40))
    @test maximum(elsewhere.z) == 0.0
    @test within(extrema(elsewhere.x), 0.5, 0.6)
    @test within(extrema(elsewhere.y), 0.5, 0.6)
    zoomed_in = sample(data, range(0.29, 0.31; length=500), range(1.39, 1.41; length=400))
    @test length(zoomed_in.x) < 30 && length(zoomed_in.y) < 30
    @test maximum(zoomed_in.z) == 5.0
  end

  @testset "function sources" begin
    line = Function1D(sin, 0, 1.0)
    @test limits(line) == (0.0, 1.0, nothing, nothing)
    xrange = range(0, 1; length=5)
    @test sample(line, xrange, nothing).y == sin.(xrange)
    surface = Function2D((x, y) -> x + 10y, 0, 1, 0, 2)
    @test limits(surface) == (0, 1, 0, 2)
    yrange = range(0, 2; length=3)
    sampled = sample(surface, xrange, yrange)
    @test sampled.z == [x + 10y for x ∈ xrange, y ∈ yrange]
    @test sampled.x == xrange && sampled.y == yrange
  end

  @testset "Point2fSet" begin
    few = Point2fSet(Point2f.([0.1, 0.9], [0.2, 0.8]), nothing)
    @test limits(few) == (0.1f0, 0.9f0, 0.2f0, 0.8f0)
    @test sample(few, range(0, 1; length=20), range(0, 1; length=20)) === few
    many = Point2fSet(Point2f.(rand(100_000), rand(100_000)), nothing)
    zoomed_out = sample(many, range(0, 1; length=20), range(0, 1; length=20))
    @test length(zoomed_out.points) == 400
    corner = sample(many, range(0, 0.25; length=20), range(0.5, 0.75; length=20))
    @test 0 < length(corner.points) ≤ 400
    @test within(xspan(corner.points), 0, 0.25; margin=1e-6)
    @test within(extrema(last, corner.points), 0.5, 0.75; margin=1e-6)
  end

  @testset "ilines" begin
    p = ilines(sin, 0, 100)
    @test p.figure isa Figure && p.axis isa Axis && p.plot isa Lines
    @test within(xspan(p.plot.positions[]), 0, 100)
    xlims!(p.axis, 10, 20)
    @test eventually(() -> within(xspan(p.plot.positions[]), 10, 20))
    positions = p.plot.positions[]
    @test last.(positions) ≈ sin.(first.(positions)) atol=1e-5
    y = 5 .* sin.(0.02π .* (1:1_000_000))
    p = ilines(y)
    q = ilines!(randn(1_000_000))
    xlims!(p.axis, 1000, 2000)
    @test eventually(() -> within(xspan(p.plot.positions[]), 1000, 2000))
    @test eventually(() -> within(xspan(InteractiveViz.plotof(q.fap).positions[]), 1000, 2000))
    @test length(p.plot.positions[]) < 10_000
    f = Figure()
    p = ilines(f[1, 1], range(0, 100; length=10_000), randn(10_000))
    @test p.plot isa Lines
    @test within(xspan(p.plot.positions[]), 0, 100)
  end

  @testset "iheatmap" begin
    p = iheatmap((x, y) -> x + 10y, 0, 1, 0, 2)
    @test p.plot isa Heatmap
    @test p.plot.inspector_label[] === InteractiveViz.inspector_label
    @test InteractiveViz.inspector_label(p.plot, (1, 1), Point3f(1, 2, 3)) == "x: 1.0\ny: 2.0\nz: 3.0"
    xlims!(p.axis, 0.2, 0.3)
    ylims!(p.axis, 1.0, 1.5)
    @test eventually(() -> within(extrema(p.plot[1][]), 0.2, 0.3) && within(extrema(p.plot[2][]), 1.0, 1.5))
    @test within(extrema(p.plot[3][]), 10.2, 15.3)
    z = randn(1000, 2000)
    p = iheatmap(range(0, 10; length=1000), range(0, 1; length=2000), z)
    q = iheatmap!(p, range(0, 10; length=100), range(0, 1; length=100), randn(100, 100))
    xlims!(p.axis, 2, 3)
    @test eventually(() -> within(extrema(p.plot[1][]), 2, 3))
    @test eventually(() -> within(extrema(InteractiveViz.plotof(q.fap)[1][]), 2, 3; margin=0.2))
    label = (plot, index, position) -> "custom"
    p = iheatmap(z; inspector_label=label)
    @test p.plot.inspector_label[] === label
  end

  @testset "iscatter" begin
    x, y = randn(1_000_000), randn(1_000_000)
    p = iscatter(x, y)
    @test p.plot isa Scatter
    settle()
    @test length(p.plot[1][]) < length(x)
    xlims!(p.axis, 0, 0.01)
    ylims!(p.axis, 0, 0.01)
    visible = count(i -> 0 ≤ x[i] ≤ 0.01 && 0 ≤ y[i] ≤ 0.01, eachindex(x))
    @test eventually(() -> within(xspan(p.plot[1][]), 0, 0.01; margin=1e-6))
    @test length(p.plot[1][]) ≤ visible
  end

  @testset "repaint" begin
    y = zeros(1000)
    p = ilines(y)
    settle()
    @test all(iszero ∘ last, p.plot.positions[])
    y .= 1
    repaint(p)
    @test all(isone ∘ last, p.plot.positions[])
  end

  @testset "redraw limit" begin
    data = CountingSource(Ref(0))
    p = InteractiveViz.iviz((x, y) -> lines(x, y), data)
    settle()
    data.calls[] = 0
    for i ∈ 1:50
      xlims!(p.axis, i, i + 10)
    end
    @test eventually(() -> within(xspan(p.plot.positions[]), 50, 60))
    settle()
    @test 1 ≤ data.calls[] ≤ 5
  end

end
