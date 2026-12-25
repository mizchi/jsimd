[private]
_build-jsimd-zig-kernel module exports max_bytes opcode_pattern:
    zig test packages/jsimd/src/{{ module }}/kernels.zig
    zig build-exe packages/jsimd/src/{{ module }}/kernels.zig -target wasm32-freestanding -mcpu=baseline+simd128 -O ReleaseSmall -fno-entry --stack 32768 --initial-memory=65536 {{ exports }} -femit-bin=packages/jsimd/src/{{ module }}/kernels.raw.wasm
    wasm-opt packages/jsimd/src/{{ module }}/kernels.raw.wasm -Oz --enable-simd -o packages/jsimd/src/{{ module }}/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/{{ module }}/kernels.wasm
    wasm-tools print packages/jsimd/src/{{ module }}/kernels.wasm | rg -q '{{ opcode_pattern }}'
    test "$(wc -c < packages/jsimd/src/{{ module }}/kernels.wasm | tr -d ' ')" -le {{ max_bytes }}

[private]
_build-jsimd-wavelet-kernel module max_bytes:
    zig test --dep wavelet_exports -Mroot=packages/jsimd/src/{{ module }}/kernels.zig -Mwavelet_exports=packages/jsimd/src/internal/wavelet_exports.zig
    zig build-exe -target wasm32-freestanding -mcpu=baseline+simd128 -O ReleaseSmall -fno-entry --stack 32768 --initial-memory=65536 --dep wavelet_exports -Mroot=packages/jsimd/src/{{ module }}/kernels.zig -Mwavelet_exports=packages/jsimd/src/internal/wavelet_exports.zig --export=build --export=select --export=access --export=rank --export=count_lt --export=quantile --export=access_many --export=rank_many --export=quantile_many -femit-bin=packages/jsimd/src/{{ module }}/kernels.raw.wasm
    wasm-opt packages/jsimd/src/{{ module }}/kernels.raw.wasm -Oz --enable-simd -o packages/jsimd/src/{{ module }}/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/{{ module }}/kernels.wasm
    wasm-tools print packages/jsimd/src/{{ module }}/kernels.wasm | rg -q 'i8x16.popcnt|v128.load'
    test "$(wc -c < packages/jsimd/src/{{ module }}/kernels.wasm | tr -d ' ')" -le {{ max_bytes }}

[private]
_build-jsimd-fm-index:
    zig test --dep wavelet -Mroot=packages/jsimd/src/fm-index-bytes/kernels.zig -Mwavelet=packages/jsimd/src/internal/wavelet_kernel.zig
    zig build-exe -target wasm32-freestanding -mcpu=baseline+simd128 -O ReleaseSmall -fno-entry --stack 32768 --initial-memory=65536 --dep wavelet -Mroot=packages/jsimd/src/fm-index-bytes/kernels.zig -Mwavelet=packages/jsimd/src/internal/wavelet_kernel.zig --export=build --export=select --export=access --export=rank --export=count_lt --export=quantile --export=access_many --export=rank_many --export=quantile_many --export=count --export=count_many --export=locate_many -femit-bin=packages/jsimd/src/fm-index-bytes/kernels.raw.wasm
    wasm-opt packages/jsimd/src/fm-index-bytes/kernels.raw.wasm -Oz --enable-simd -o packages/jsimd/src/fm-index-bytes/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/fm-index-bytes/kernels.wasm
    wasm-tools print packages/jsimd/src/fm-index-bytes/kernels.wasm | rg -q 'i8x16.popcnt|v128.load'
    test "$(wc -c < packages/jsimd/src/fm-index-bytes/kernels.wasm | tr -d ' ')" -le 3080

[private]
_build-jsimd-shared-buffer:
    zig test packages/jsimd/src/shared-buffer/kernels.zig
    zig build-exe packages/jsimd/src/shared-buffer/kernels.zig -target wasm32-freestanding -mcpu=baseline+simd128+atomics+bulk_memory -O ReleaseSmall -fno-entry --stack 32768 --initial-memory=65536 --max-memory=4294967296 --import-memory --shared-memory --export=fill_u32 --export=copy_bytes --export=reduce_shards_or --export=reduce_shards_and --export=reduce_shards_sum_u32 -femit-bin=packages/jsimd/src/shared-buffer/kernels.raw.wasm
    wasm-opt packages/jsimd/src/shared-buffer/kernels.raw.wasm -Oz --enable-simd --enable-threads --enable-bulk-memory -o packages/jsimd/src/shared-buffer/kernels.wasm
    wasm-tools validate --features threads,simd packages/jsimd/src/shared-buffer/kernels.wasm
    test "$(wc -c < packages/jsimd/src/shared-buffer/kernels.wasm | tr -d ' ')" -le 700

build:
    just _build-jsimd-zig-kernel adaptive-simd-page-i32 '--export=decode_raw --export=decode_for --export=sum_raw --export=sum_for --export=scan_eq_raw --export=scan_eq_for --export=scan_lt_raw --export=scan_lt_for --export=scan_between_raw --export=scan_between_for --export=gather_raw --export=gather_for --export=decode_dictionary --export=sum_dictionary --export=scan_eq_dictionary --export=scan_lt_dictionary --export=scan_between_dictionary --export=gather_dictionary --export=decode_sparse --export=sum_sparse --export=scan_eq_sparse --export=scan_lt_sparse --export=scan_between_sparse --export=gather_sparse --export=decode_rle --export=sum_rle --export=scan_eq_rle --export=scan_lt_rle --export=scan_between_rle --export=gather_rle --export=mask_and --export=mask_or --export=mask_andnot --export=mask_not --export=mask_count' 4150 'i32x4.bitmask|i8x16.bitmask'
    wasm-tools strip -a packages/jsimd/src/bytes/kernels.wat -o packages/jsimd/src/bytes/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/bytes/kernels.wasm
    wasm-tools print packages/jsimd/src/bytes/kernels.wasm | rg -q 'find_byte|reverse_find_byte|index_of_subarray|i8x16.bitmask'
    test "$(wc -c < packages/jsimd/src/bytes/kernels.wasm | tr -d ' ')" -le 1000
    just _build-jsimd-zig-kernel bitmap '--export=and --export=or --export=xor --export=and_not --export=count --export=intersection_count' 620 'i8x16.popcnt|v128.andnot'
    just _build-jsimd-zig-kernel bit-matrix '--export=row_count --export=transpose --export=boolean_multiply --export=sparse_has' 825 'i8x16.popcnt|v128.any_true'
    just _build-jsimd-zig-kernel bit-histogram32 '--export=add' 550 'i8x16.add|i8x16.ne'
    just _build-jsimd-zig-kernel byte-key-flat-hash '--export=init_controls --export=find --export=insert_map --export=remove --export=insert_map_many --export=lookup_many --export=rehash_map' 1620 'i8x16.eq|v128.load'
    just _build-jsimd-zig-kernel binary-vector-index '--export=distance_many --export=pdx_distance_many --export=pdx_distance_selected' 875 'i8x16.popcnt|f32x4.mul'
    just _build-jsimd-zig-kernel blocked-vector-array '--export=squared_distance_many --export=l1_distance_many --export=inner_product_many --export=top_k --export=top_k_inner_product' 1650 'f32x4.abs|f32x4.mul'
    just _build-jsimd-zig-kernel bit-sliced-column '--export=scan_eq --export=scan_lt --export=scan_between --export=mask_and --export=mask_or --export=mask_andnot --export=mask_count' 1020 'v128.andnot|i8x16.popcnt'
    just _build-jsimd-zig-kernel endian '--export=byte_swap32' 220 'i8x16.shuffle'
    just _build-jsimd-zig-kernel elias-fano-sequence '--export=build_rank_index --export=at --export=lower_bound --export=at_many --export=lower_bound_many --export=decode_into' 1100 'i8x16.popcnt|v128.load'
    just _build-jsimd-zig-kernel flat-hash '--export=init_controls --export=find --export=insert_set --export=insert_map --export=remove --export=lookup_many --export=map_lookup_many --export=insert_set_many --export=insert_map_many --export=rehash_set --export=rehash_map --export=find_u64 --export=insert_map_u64 --export=remove_u64 --export=insert_map_many_u64 --export=map_lookup_many_u64 --export=rehash_map_u64' 2720 'i8x16.bitmask'
    just _build-jsimd-zig-kernel flat-hash-fixed16 '--export=init_controls --export=find --export=insert_map --export=remove --export=insert_map_many --export=lookup_many --export=rehash_map' 1180 'v128.any_true|v128.load'
    just _build-jsimd-zig-kernel fingerprint-group16 '--export=match_mask --export=empty_mask --export=deleted_mask --export=match_many --export=table_probe_many' 420 'i8x16.bitmask'
    just _build-jsimd-zig-kernel f32-vector '--export=dot --export=squared_distance --export=norm --export=cosine_similarity --export=axpy' 575 'f32x4.mul|f32x4.add'
    just _build-jsimd-zig-kernel i32-array '--export=sum --export=min --export=max --export=equal --export=add' 600 'i64x2.add|i32x4.add'
    just _build-jsimd-zig-kernel matrix2d '--export=add --export=scale --export=matmul' 390 'f32x4.mul|f32x4.add'
    just _build-jsimd-zig-kernel matrix3d '--export=add --export=scale --export=batched_matmul' 480 'f32x4.mul|f32x4.add'
    just _build-jsimd-zig-kernel rank-select-bit-vector '--export=build_rank_index --export=rank1 --export=select1 --export=select0 --export=rank1_many --export=rank0_many --export=select1_many --export=select0_many --export=next1 --export=prev1 --export=next0 --export=prev0' 1520 'i8x16.popcnt|v128.load'
    just _build-jsimd-zig-kernel roaring-bitmap '--export=bitmap_and_count --export=bitmap_intersects --export=bitmap_and_into --export=bitmap_or_into --export=bitmap_xor_into --export=bitmap_and_not_into --export=array_array_count --export=array_array_intersects --export=array_array_and_into --export=array_bitmap_count --export=array_bitmap_intersects --export=array_bitmap_and_into' 1740 'i8x16.popcnt|v128.andnot'
    just _build-jsimd-shared-buffer
    just _build-jsimd-zig-kernel static-mphf-u32 '--export=lookup --export=lookup_many' 750 'i32x4.mul'
    just _build-jsimd-zig-kernel packed-delta-uint32-list '--export=init_shuffle_table --export=at --export=lower_bound --export=decode_range --export=intersect_into' 1540 'i32x4.add|i8x16.shuffle'
    just _build-jsimd-wavelet-kernel wavelet-matrix-uint16 2320
    just _build-jsimd-wavelet-kernel wavelet-matrix-uint32 2290
    just _build-jsimd-wavelet-kernel wavelet-matrix-uint8 2320
    just _build-jsimd-fm-index
    just _build-jsimd-zig-kernel compressed-string-table '--export=decode --export=equals --export=equals_many' 875 'i8x16.eq|v128.load'
    just _build-jsimd-zig-kernel columnar '--export=scan_i32_eq_raw --export=scan_i32_eq_for --export=scan_i32_lt_raw --export=scan_i32_lt_for --export=scan_i32_between_raw --export=scan_i32_between_for --export=scan_u32_eq_raw --export=scan_u32_eq_for --export=scan_u32_lt_raw --export=scan_u32_lt_for --export=scan_u32_between_raw --export=scan_u32_between_for --export=scan_u8_eq --export=scan_u8_lt --export=scan_u8_between --export=gather_i32_constant --export=gather_i32_raw --export=gather_i32_for --export=gather_u8 --export=mask_and --export=mask_or --export=mask_andnot --export=mask_not --export=mask_count --export=mask_positions_into' 3120 'i32x4.lt_u|i8x16.popcnt'
    just _build-jsimd-zig-kernel blocked-bloom-filter '--export=add_many --export=may_contain_many --export=merge' 575 'i32x4.all_true|v128.or'
    just _build-jsimd-zig-kernel ultra-log-log '--export=add_u32_many --export=merge_state' 900 'i8x16.max_u|v128.bitselect'
    wasm-tools strip -a packages/olap/src/kernels.wat -o packages/olap/src/kernels.wasm
    wasm-tools strip -a packages/olap/src/radix_order_u32.wat -o packages/olap/src/radix_order_u32.wasm
    wasm-tools strip -a experiments/parallel-hybrid-query/kernels.wat -o experiments/parallel-hybrid-query/kernels.wasm
    wasm-tools strip -a experiments/parallel-columnar-selection/kernels.wat -o experiments/parallel-columnar-selection/kernels.wasm
    wasm-tools strip -a experiments/parallel-bloom-filter/kernels.wat -o experiments/parallel-bloom-filter/kernels.wasm
    wasm-tools strip -a experiments/ui-core-simd/signals.wat -o experiments/ui-core-simd/signals.wasm
    wasm-tools strip -a experiments/ui-core-simd/patch_tape.wat -o experiments/ui-core-simd/patch_tape.wasm
    wasm-tools strip -a experiments/ui-core-simd/life_step.wat -o experiments/ui-core-simd/life_step.wasm
    wasm-tools strip -a experiments/radix-sort-block/kernels.wat -o experiments/radix-sort-block/kernels.wasm
    wasm-tools strip -a experiments/ultra-log-log/kernels.wat -o experiments/ultra-log-log/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/adaptive-simd-page-i32/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/bytes/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/bitmap/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/bit-matrix/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/bit-histogram32/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/byte-key-flat-hash/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/binary-vector-index/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/blocked-vector-array/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/bit-sliced-column/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/endian/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/elias-fano-sequence/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/flat-hash/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/flat-hash-fixed16/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/fingerprint-group16/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/f32-vector/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/i32-array/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/matrix2d/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/matrix3d/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/rank-select-bit-vector/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/roaring-bitmap/kernels.wasm
    wasm-tools validate --features threads,simd packages/jsimd/src/shared-buffer/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/static-mphf-u32/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/packed-delta-uint32-list/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/wavelet-matrix-uint16/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/wavelet-matrix-uint32/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/wavelet-matrix-uint8/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/fm-index-bytes/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/compressed-string-table/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/columnar/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/blocked-bloom-filter/kernels.wasm
    wasm-tools validate --features simd packages/jsimd/src/ultra-log-log/kernels.wasm
    wasm-tools validate --features threads,simd packages/olap/src/kernels.wasm
    wasm-tools validate --features simd packages/olap/src/radix_order_u32.wasm
    wasm-tools validate --features threads,simd experiments/parallel-hybrid-query/kernels.wasm
    wasm-tools validate --features threads,simd experiments/parallel-columnar-selection/kernels.wasm
    wasm-tools validate --features threads,simd experiments/parallel-bloom-filter/kernels.wasm
    wasm-tools validate --features simd experiments/ui-core-simd/signals.wasm
    wasm-tools validate --features simd experiments/ui-core-simd/patch_tape.wasm
    wasm-tools validate --features simd experiments/ui-core-simd/life_step.wasm
    wasm-tools validate --features simd experiments/radix-sort-block/kernels.wasm
    wasm-tools validate --features simd experiments/ultra-log-log/kernels.wasm
    wasm-tools print packages/jsimd/src/adaptive-simd-page-i32/kernels.wasm | rg -q 'scan_between_for|scan_between_raw|scan_between_rle|scan_between_dictionary|scan_between_sparse|gather_sparse|sum_sparse|mask_count'
    ! wasm-tools print packages/jsimd/src/adaptive-simd-page-i32/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|lookup_many|quantile_many|lower_bound_many|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/bytes/kernels.wasm | rg -q 'find_byte'
    ! wasm-tools print packages/jsimd/src/bytes/kernels.wasm | rg -q 'byte_swap32|intersection_count|\(export "dot"'
    wasm-tools print packages/jsimd/src/bitmap/kernels.wasm | rg -q 'intersection_count'
    ! wasm-tools print packages/jsimd/src/bitmap/kernels.wasm | rg -q 'find_byte|\(export "dot"'
    wasm-tools print packages/jsimd/src/bit-matrix/kernels.wasm | rg -q 'boolean_multiply|transpose|sparse_has|v128.any_true'
    wasm-tools print packages/jsimd/src/bit-histogram32/kernels.wasm | rg -q 'add|i8x16.ne|i8x16.sub'
    wasm-tools print packages/jsimd/src/byte-key-flat-hash/kernels.wasm | rg -q 'lookup_many|insert_map_many|v128.any_true'
    wasm-tools print packages/jsimd/src/binary-vector-index/kernels.wasm | rg -q 'distance_many|pdx_distance_many|pdx_distance_selected|i8x16.popcnt'
    wasm-tools print packages/jsimd/src/blocked-vector-array/kernels.wasm | rg -q 'squared_distance_many|l1_distance_many|inner_product_many|top_k_inner_product|f32x4.abs'
    wasm-tools print packages/jsimd/src/bit-sliced-column/kernels.wasm | rg -q 'scan_eq|scan_between|mask_count'
    ! wasm-tools print packages/jsimd/src/bit-sliced-column/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|lookup_many|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/endian/kernels.wasm | rg -q 'byte_swap32'
    ! wasm-tools print packages/jsimd/src/endian/kernels.wasm | rg -q 'find_byte|intersection_count|\(export "dot"'
    wasm-tools print packages/jsimd/src/elias-fano-sequence/kernels.wasm | rg -q 'build_rank_index|lower_bound_many|decode_into'
    ! wasm-tools print packages/jsimd/src/elias-fano-sequence/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|bitmap_and_count|decode_range|lookup_many|quantile_many|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/flat-hash/kernels.wasm | rg -q 'lookup_many|insert_map_many|map_lookup_many_u64|rehash_map_u64|rehash_set'
    ! wasm-tools print packages/jsimd/src/flat-hash/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/flat-hash-fixed16/kernels.wasm | rg -q 'lookup_many|insert_map_many|i32x4.ne|v128.any_true'
    wasm-tools print packages/jsimd/src/fingerprint-group16/kernels.wasm | rg -q 'match_many|i8x16.bitmask'
    wasm-tools print packages/jsimd/src/f32-vector/kernels.wasm | rg -q 'squared_distance|norm|cosine_similarity|\(export "dot"'
    ! wasm-tools print packages/jsimd/src/f32-vector/kernels.wasm | rg -q 'find_byte|intersection_count'
    wasm-tools print packages/jsimd/src/i32-array/kernels.wasm | rg -q '\(export "sum"'
    ! wasm-tools print packages/jsimd/src/i32-array/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|\(export "dot"'
    wasm-tools print packages/jsimd/src/matrix2d/kernels.wasm | rg -q 'matmul'
    ! wasm-tools print packages/jsimd/src/matrix2d/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|\(export "dot"'
    wasm-tools print packages/jsimd/src/matrix3d/kernels.wasm | rg -q 'batched_matmul'
    ! wasm-tools print packages/jsimd/src/matrix3d/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/rank-select-bit-vector/kernels.wasm | rg -q 'build_rank_index|select1|select0|rank0_many|next0|prev0'
    ! wasm-tools print packages/jsimd/src/rank-select-bit-vector/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/roaring-bitmap/kernels.wasm | rg -q 'bitmap_and_count|bitmap_or_into|bitmap_xor_into|bitmap_and_not_into|array_bitmap_and_into'
    ! wasm-tools print packages/jsimd/src/roaring-bitmap/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/shared-buffer/kernels.wasm | rg -q 'copy_bytes|reduce_shards_or|reduce_shards_and|reduce_shards_sum_u32|v128.or|v128.and|i32x4.add|i32x4.splat|v128.load|shared'
    wasm-tools print packages/jsimd/src/static-mphf-u32/kernels.wasm | rg -q 'lookup_many|i32x4.mul'
    ! wasm-tools print packages/jsimd/src/static-mphf-u32/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|quantile_many|lower_bound_many|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/packed-delta-uint32-list/kernels.wasm | rg -q 'init_shuffle_table|decode_range|intersect_into'
    ! wasm-tools print packages/jsimd/src/packed-delta-uint32-list/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/wavelet-matrix-uint16/kernels.wasm | rg -q 'access_many|rank_many|quantile_many|count_lt'
    ! wasm-tools print packages/jsimd/src/wavelet-matrix-uint16/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|bitmap_and_count|decode_range|lookup_many|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/wavelet-matrix-uint32/kernels.wasm | rg -q 'access_many|rank_many|quantile_many|count_lt'
    ! wasm-tools print packages/jsimd/src/wavelet-matrix-uint32/kernels.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|bitmap_and_count|decode_range|lookup_many|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/wavelet-matrix-uint8/kernels.wasm | rg -q 'access_many|rank_many|quantile_many|count_lt'
    wasm-tools print packages/jsimd/src/fm-index-bytes/kernels.wasm | rg -q 'count_many|i8x16.popcnt'
    wasm-tools print packages/jsimd/src/compressed-string-table/kernels.wasm | rg -q 'equals_many|i8x16.ne|v128.any_true'
    wasm-tools print packages/jsimd/src/columnar/kernels.wasm | rg -q 'scan_i32_between_for|scan_u32_between_for|i32x4.lt_u|scan_u8_eq|gather_i32_for|gather_u8|mask_positions_into|i8x16.popcnt'
    ! wasm-tools print packages/jsimd/src/columnar/kernels.wasm | rg -q 'find_byte|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|lookup_many|quantile_many|lower_bound_many|\(export "dot"|\(export "matmul"'
    wasm-tools print packages/jsimd/src/blocked-bloom-filter/kernels.wasm | rg -q 'add_many|may_contain_many|merge|i32x4.all_true'
    wasm-tools print packages/jsimd/src/ultra-log-log/kernels.wasm | rg -q 'add_u32_many|merge_state|i8x16.max_u|v128.bitselect'
    wasm-tools print packages/olap/src/kernels.wasm | rg -q 'local_group_find|local_group_update_i32|local_group_aggregate_i32|local_group_aggregate_between_i32_u32|local_group_merge_partition|hash_join_build_u32|hash_join_count_u32|hash_join_probe_u32|merge_aggregate_state_blocks|scan_i32_between_aggregate|aggregate_i32_constant|scan_adaptive_i32_between_aggregate|scan_i32_between_group_by_u8|i64x2.add|i32x4.min_s|i32x4.max_s|i64x2.extend_low_i32x4_s|i32x4.bitmask|shared'
    wasm-tools print packages/olap/src/radix_order_u32.wasm | rg -q 'sort_u32_pairs|v128.store'
    wasm-tools print experiments/parallel-hybrid-query/kernels.wasm | rg -q 'scan_i32_between_mask|masked_squared_l2_top1_pdx64|masked_squared_l2_topk_pdx64|masked_squared_l2_topk_pdx64_pruned|masked_hamming_top1|masked_hamming_topk|pdx64_squared_l2_selected|i32x4.bitmask|f32x4.mul|i8x16.popcnt|shared'
    wasm-tools print experiments/parallel-columnar-selection/kernels.wasm | rg -q 'scan_i32_between_mask|mask_and|aggregate_i32_mask|i32x4.bitmask|i64x2.add|shared'
    wasm-tools print experiments/parallel-bloom-filter/kernels.wasm | rg -q 'add_many|may_contain_many|i32x4.all_true|shared'
    wasm-tools print experiments/radix-sort-block/kernels.wasm | rg -q 'sort_u32_pairs|sort_u32|sort_u64|v128.store'
    wasm-tools print experiments/ultra-log-log/kernels.wasm | rg -q 'build_u32|merge_states|i8x16.max_u|v128.bitselect'
    wasm-tools print experiments/ui-core-simd/signals.wasm | rg -q 'union_subscriber_rows|v128.or'
    ! wasm-tools print experiments/ui-core-simd/signals.wasm | rg -q 'classify_nodes|i32x4.ne'
    wasm-tools print experiments/ui-core-simd/patch_tape.wasm | rg -q 'collect_changed|i32x4.ne|i32x4.bitmask'
    wasm-tools print experiments/ui-core-simd/life_step.wasm | rg -q 'i8x16.add|i8x16.eq|i8x16.bitmask'

test-olap-package: build
    deno test -A packages/olap/src

test-parallel-columnar-query: test-olap-package

test-parallel-hybrid-query: build
    deno test -A experiments/parallel-hybrid-query

test-parallel-columnar-selection: build
    deno test -A experiments/parallel-columnar-selection

test-parallel-bloom-filter: build
    deno test -A experiments/parallel-bloom-filter

test-radix-sort-block: build
    deno test -A experiments/radix-sort-block

test-ultra-log-log: build
    deno test -A experiments/ultra-log-log

test-ui-core-simd: build check-ui-core-entrypoints check-ui-pixel-bundles
    deno test -A experiments/ui-core-simd

check-ui-core-entrypoints:
    mkdir -p experiments/ui-core-simd/fixtures/dist
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/signals-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/signals.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/computed-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/computed.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/atomics-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/atomics.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/atomic-input-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/atomic-input.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/atomic-input-dom-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/atomic-input-dom.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/diagnostics-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/diagnostics.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/regions-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/regions.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/segmented-scheduler-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/segmented-scheduler.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/dynamic-regions-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/dynamic-regions.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/patch-tape-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/patch-tape.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/patch-tape-text-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/patch-tape-text.js
    pnpm --config.verify-deps-before-run=false exec esbuild experiments/ui-core-simd/fixtures/signals-patch-tape-text-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/ui-core-simd/fixtures/dist/signals-patch-tape-text.js
    ! rg -q 'classify_nodes|reconciler\.wasm' experiments/ui-core-simd/fixtures/dist/signals.js
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/signals.js | wc -c | tr -d ' ')" -le 2650
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/computed.js | wc -c | tr -d ' ')" -le 2700
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/atomics.js | wc -c | tr -d ' ')" -le 950
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/atomic-input.js | wc -c | tr -d ' ')" -le 1200
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/atomic-input-dom.js | wc -c | tr -d ' ')" -le 1500
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/diagnostics.js | wc -c | tr -d ' ')" -le 500
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/regions.js | wc -c | tr -d ' ')" -le 900
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/segmented-scheduler.js | wc -c | tr -d ' ')" -le 3075
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/dynamic-regions.js | wc -c | tr -d ' ')" -le 3650
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/patch-tape.js | wc -c | tr -d ' ')" -le 1800
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/patch-tape-text.js | wc -c | tr -d ' ')" -le 1500
    test "$(gzip -9 -c experiments/ui-core-simd/fixtures/dist/signals-patch-tape-text.js | wc -c | tr -d ' ')" -le 3500
    test "$(wc -c < experiments/ui-core-simd/signals.wasm | tr -d ' ')" -le 220
    test "$(wc -c < experiments/ui-core-simd/patch_tape.wasm | tr -d ' ')" -le 420
    test "$(wc -c < experiments/ui-core-simd/life_step.wasm | tr -d ' ')" -le 700
    test ! -e experiments/ui-core-simd/reconciler.ts
    test ! -e experiments/ui-core-simd/reconciler.wasm
    test ! -e experiments/ui-core-simd/packed_list.ts
    test ! -e experiments/ui-core-simd/ui.ts

bench-ui-core-simd: build
    deno bench -A experiments/ui-core-simd/bench.ts

bench-ui-core-segments: build
    deno bench -A experiments/ui-core-simd/segmented_scheduler_bench.ts

bench-ui-core-patch-tape: build
    deno bench -A experiments/ui-core-simd/patch_tape_bench.ts

bench-ui-core-atomics: build
    deno run -A experiments/ui-core-simd/atomic_worker_bench.ts

bench-ui-core-atomic-input:
    deno bench -A experiments/ui-core-simd/atomic_input_bench.ts

bench-ui-life-kernel: build
    deno run -A experiments/ui-core-simd/life_kernel_bench.ts

bench-ui-pixel-browser: build-ui-comparison
    deno run -A tools/bench-ui-pixel-browser.ts

build-ui-comparison:
    pnpm --config.verify-deps-before-run=false exec tsc -p experiments/ui-core-simd/browser-ui/tsconfig.json
    pnpm --config.verify-deps-before-run=false exec vite build experiments/ui-core-simd/browser-ui

check-ui-pixel-bundles: build-ui-comparison
    test "$(gzip -9 -c experiments/ui-core-simd/browser-ui/dist/assets/pixel_demo-*.js | wc -c | tr -d ' ')" -le 5000
    test "$(gzip -9 -c experiments/ui-core-simd/browser-ui/dist/assets/pixel_active_runtime-*.js | wc -c | tr -d ' ')" -le 1700
    test "$(gzip -9 -c experiments/ui-core-simd/browser-ui/dist/assets/pixel_webgpu-*.js | wc -c | tr -d ' ')" -le 3700
    test "$(gzip -9 -c experiments/ui-core-simd/browser-ui/dist/assets/pixel_worker_client-*.js | wc -c | tr -d ' ')" -le 2000
    test "$(gzip -9 -c experiments/ui-core-simd/browser-ui/dist/assets/pixel_worker-*.js | wc -c | tr -d ' ')" -le 5300

dev-ui-comparison:
    pnpm --config.verify-deps-before-run=false exec vite --host 127.0.0.1 experiments/ui-core-simd/browser-ui

build-pixel-gear-zig:
    zig test experiments/pixel-gear/zig/kernel.zig
    zig build-exe experiments/pixel-gear/zig/kernel.zig -target wasm32-freestanding -mcpu=baseline+simd128 -O ReleaseSmall -fno-entry --import-memory --stack 65536 --initial-memory=131072 --export=gear_contains --export=advance_gear --export=step_pixel_world --export=scan_gel_boundary --export=classify_gel_fracture -femit-bin=experiments/pixel-gear/zig/kernel.raw.wasm
    wasm-tools validate --features simd,saturating-float-to-int experiments/pixel-gear/zig/kernel.raw.wasm
    wasm-tools print experiments/pixel-gear/zig/kernel.raw.wasm | rg -q 'scan_gel_boundary|classify_gel_fracture|advance_gear|step_pixel_world'
    wasm-tools print experiments/pixel-gear/zig/kernel.raw.wasm | rg -q 'v128.load|f32x4.mul|f32x4.le'
    wasm-tools print experiments/pixel-gear/zig/kernel.raw.wasm | rg -q 'i32x4.bitmask|v128.bitselect'
    ! wasm-tools validate --features=-simd experiments/pixel-gear/zig/kernel.raw.wasm
    wasm-tools strip -a experiments/pixel-gear/zig/kernel.raw.wasm -o experiments/pixel-gear/zig/kernel.stripped.wasm
    wasm-opt experiments/pixel-gear/zig/kernel.stripped.wasm -Oz --enable-simd --enable-nontrapping-float-to-int -o experiments/pixel-gear/zig/kernel.wasm
    wasm-tools validate --features simd,saturating-float-to-int experiments/pixel-gear/zig/kernel.wasm
    test "$(wc -c < experiments/pixel-gear/zig/kernel.raw.wasm | tr -d ' ')" -le 12800
    test "$(wc -c < experiments/pixel-gear/zig/kernel.wasm | tr -d ' ')" -le 11500
    test "$(gzip -9 -n -c experiments/pixel-gear/zig/kernel.wasm | wc -c | tr -d ' ')" -le 7500

build-pixel-gear-experiment: build-pixel-gear-zig
    pnpm --config.verify-deps-before-run=false exec tsc -p experiments/pixel-gear/browser/tsconfig.json
    pnpm --config.verify-deps-before-run=false exec vite build experiments/pixel-gear/browser

test-pixel-gear-experiment: build-pixel-gear-experiment
    test "$(gzip -9 -n -c experiments/pixel-gear/browser/dist/assets/*.js | wc -c | tr -d ' ')" -le 10700
    deno test -A experiments/pixel-gear

dev-pixel-gear-experiment:
    pnpm --config.verify-deps-before-run=false exec vite --host 127.0.0.1 experiments/pixel-gear/browser

bench-pixel-gear-experiment: build-pixel-gear-zig
    deno bench -A experiments/pixel-gear/bench.ts

# Needs Blood 0.0.22, wasm-tools and Binaryen. The other recipes use the committed module.
build-pixel-gear-blood:
    cd experiments/pixel-gear/blood && blood check && blood test
    cd experiments/pixel-gear/blood && blood build pixel --target wasm32-unknown-unknown --release --opt z --emit cdylib -o kernel.raw.wasm
    wasm-tools print experiments/pixel-gear/blood/kernel.raw.wasm | rg -q 'v128.load|f32x4.mul|f32x4.le'
    wasm-tools print experiments/pixel-gear/blood/kernel.raw.wasm | rg -q 'i32x4.bitmask|v128.bitselect'
    wasm-tools strip -a experiments/pixel-gear/blood/kernel.raw.wasm -o experiments/pixel-gear/blood/kernel.stripped.wasm
    wasm-opt experiments/pixel-gear/blood/kernel.stripped.wasm -Oz --enable-simd --enable-nontrapping-float-to-int --enable-bulk-memory --enable-sign-ext --enable-mutable-globals -o experiments/pixel-gear/blood/kernel.wasm
    wasm-tools validate experiments/pixel-gear/blood/kernel.wasm
    test "$(wc -c < experiments/pixel-gear/blood/kernel.wasm | tr -d ' ')" -le 12500
    test "$(gzip -9 -n -c experiments/pixel-gear/blood/kernel.wasm | wc -c | tr -d ' ')" -le 6700

# Replays the browser scene natively and compares every tick with the TypeScript and Zig engine.
test-pixel-gear-blood: build-pixel-gear-blood
    cd experiments/pixel-gear/blood && blood run --release pixel.main -- 2000 --trace > trace.csv
    cd experiments/pixel-gear/blood && deno run -A trace.ts < trace.csv
    deno test -A experiments/pixel-gear/blood_test.ts

run-pixel-gear-blood ticks="600":
    cd experiments/pixel-gear/blood && blood run --release pixel.main -- {{ticks}}

bench-pixel-gear-blood:
    cd experiments/pixel-gear/blood && blood bench

bench-ultra-log-log: build
    deno run -A experiments/ultra-log-log/bench.ts

bench-record-ultra-log-log: build
    JSIMD_ULL_OUTPUT=experiments/ultra-log-log/benchmarks/isolated-build-merge.json deno run -A experiments/ultra-log-log/bench.ts

test-dynamic-wasm-fusion:
    deno test -A experiments/dynamic-wasm-fusion

bench-dynamic-wasm-fusion:
    deno run -A experiments/dynamic-wasm-fusion/bench.ts

bench-record-dynamic-wasm-fusion:
    JSIMD_FUSION_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/baseline.json deno run -A experiments/dynamic-wasm-fusion/bench.ts

bench-dynamic-wasm-fusion-gemm: build
    deno run -A experiments/dynamic-wasm-fusion/gemm_bench.ts

bench-record-dynamic-wasm-fusion-gemm: build
    JSIMD_FUSION_GEMM_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm.json deno run -A experiments/dynamic-wasm-fusion/gemm_bench.ts

bench-dynamic-wasm-fusion-gemm-tiles:
    deno run -A experiments/dynamic-wasm-fusion/gemm_tile_bench.ts

bench-record-dynamic-wasm-fusion-gemm-tiles:
    JSIMD_FUSION_TILE_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm-row-tiles.json deno run -A experiments/dynamic-wasm-fusion/gemm_tile_bench.ts

bench-dynamic-wasm-fusion-gemm-tiles-isolated-deno:
    JSIMD_FUSION_TILE_RUNTIME=deno deno run -A experiments/dynamic-wasm-fusion/gemm_tile_isolated_bench.ts

bench-record-dynamic-wasm-fusion-gemm-tiles-isolated-deno:
    JSIMD_FUSION_TILE_RUNTIME=deno JSIMD_FUSION_TILE_ISOLATED_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm-row-tiles-isolated-deno.json deno run -A experiments/dynamic-wasm-fusion/gemm_tile_isolated_bench.ts

bench-dynamic-wasm-fusion-gemm-tiles-isolated-node:
    JSIMD_FUSION_TILE_RUNTIME=node deno run -A experiments/dynamic-wasm-fusion/gemm_tile_isolated_bench.ts

bench-record-dynamic-wasm-fusion-gemm-tiles-isolated-node:
    JSIMD_FUSION_TILE_RUNTIME=node JSIMD_FUSION_TILE_ISOLATED_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm-row-tiles-isolated-node.json deno run -A experiments/dynamic-wasm-fusion/gemm_tile_isolated_bench.ts

bench-dynamic-wasm-fusion-gemm-tiles-isolated-browser:
    pnpm exec tsc -p experiments/dynamic-wasm-fusion/browser-gemm-tiles/tsconfig.json
    pnpm exec vite build experiments/dynamic-wasm-fusion/browser-gemm-tiles
    deno run -A experiments/dynamic-wasm-fusion/gemm_tile_browser_bench.ts

bench-record-dynamic-wasm-fusion-gemm-tiles-isolated-browser:
    pnpm exec tsc -p experiments/dynamic-wasm-fusion/browser-gemm-tiles/tsconfig.json
    pnpm exec vite build experiments/dynamic-wasm-fusion/browser-gemm-tiles
    JSIMD_FUSION_TILE_BROWSER_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm-row-tiles-isolated-chromium.json deno run -A experiments/dynamic-wasm-fusion/gemm_tile_browser_bench.ts

bench-dynamic-wasm-fusion-gemm-relaxed:
    deno run -A experiments/dynamic-wasm-fusion/gemm_relaxed_bench.ts

bench-record-dynamic-wasm-fusion-gemm-relaxed:
    JSIMD_FUSION_RELAXED_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm-relaxed-madd.json deno run -A experiments/dynamic-wasm-fusion/gemm_relaxed_bench.ts

bench-dynamic-wasm-fusion-gemm-unroll:
    deno run -A experiments/dynamic-wasm-fusion/gemm_unroll_bench.ts

bench-record-dynamic-wasm-fusion-gemm-unroll:
    JSIMD_FUSION_UNROLL_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm-inner-unroll.json deno run -A experiments/dynamic-wasm-fusion/gemm_unroll_bench.ts

bench-dynamic-wasm-fusion-gemm-packing:
    deno run -A experiments/dynamic-wasm-fusion/gemm_packing_bench.ts

bench-record-dynamic-wasm-fusion-gemm-packing:
    JSIMD_FUSION_PACK_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm-packed-b.json deno run -A experiments/dynamic-wasm-fusion/gemm_packing_bench.ts

bench-dynamic-wasm-fusion-gemm-blocking:
    deno run -A experiments/dynamic-wasm-fusion/gemm_cache_blocking_bench.ts

bench-record-dynamic-wasm-fusion-gemm-blocking:
    JSIMD_FUSION_BLOCK_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm-cache-blocking.json deno run -A experiments/dynamic-wasm-fusion/gemm_cache_blocking_bench.ts

bench-dynamic-wasm-fusion-gemm-shared-b-batch:
    deno run -A experiments/dynamic-wasm-fusion/gemm_shared_b_batch_bench.ts

bench-record-dynamic-wasm-fusion-gemm-shared-b-batch:
    JSIMD_FUSION_BATCH_OUTPUT=experiments/dynamic-wasm-fusion/benchmarks/gemm-shared-b-batch.json deno run -A experiments/dynamic-wasm-fusion/gemm_shared_b_batch_bench.ts

check-dynamic-wasm-fusion-bundle-size:
    mkdir -p experiments/dynamic-wasm-fusion/fixtures/dist
    pnpm exec esbuild experiments/dynamic-wasm-fusion/fixtures/map-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/dynamic-wasm-fusion/fixtures/dist/map.js
    pnpm exec esbuild experiments/dynamic-wasm-fusion/fixtures/gemm-entry.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/dynamic-wasm-fusion/fixtures/dist/gemm.js
    pnpm exec esbuild experiments/dynamic-wasm-fusion/mod.ts --bundle --format=esm --platform=browser --target=es2022 --minify --outfile=experiments/dynamic-wasm-fusion/fixtures/dist/mod.js
    test "$(gzip -9 -c experiments/dynamic-wasm-fusion/fixtures/dist/map.js | wc -c | tr -d ' ')" -le 2400
    test "$(gzip -9 -c experiments/dynamic-wasm-fusion/fixtures/dist/gemm.js | wc -c | tr -d ' ')" -le 4500
    test "$(gzip -9 -c experiments/dynamic-wasm-fusion/fixtures/dist/mod.js | wc -c | tr -d ' ')" -le 5600

test-striped-roaring-bitmap: build
    deno test -A experiments/striped-roaring-bitmap

bench-record-vitest suite output:
    deno run -A packages/bench/src/record_vitest.ts {{ suite }} {{ output }}

bench-record-all-vitest:
    deno run -A packages/bench/src/record_all_vitest.ts

bench-record-multithread-vector-search: build
    JSIMD_EXAMPLE_VECTOR_OUTPUT=examples/multithread-vector-search/benchmarks/baseline.json deno run -A examples/multithread-vector-search/bench.ts

bench-parallel-columnar-query: build
    deno run -A experiments/parallel-columnar-query/bench.ts

bench-record-parallel-columnar-query: build
    JSIMD_QUERY_OUTPUT=experiments/parallel-columnar-query/benchmarks/baseline.json deno run -A experiments/parallel-columnar-query/bench.ts

bench-striped-roaring-bitmap: build
    deno run -A experiments/striped-roaring-bitmap/bench.ts

bench-record-striped-roaring-bitmap: build
    JSIMD_STRIPED_ROARING_OUTPUT=experiments/striped-roaring-bitmap/benchmarks/resident-intersection-batch.json deno run -A experiments/striped-roaring-bitmap/bench.ts

bench-parallel-columnar-group-by: build
    deno run -A experiments/parallel-columnar-query/group_bench.ts

bench-parallel-columnar-local-group-hash: build
    deno run -A experiments/parallel-columnar-query/local_group_hash_bench.ts

bench-record-parallel-columnar-local-group-hash: build
    JSIMD_LOCAL_GROUP_OUTPUT=experiments/parallel-columnar-query/benchmarks/local-group-hash.json deno run -A experiments/parallel-columnar-query/local_group_hash_bench.ts

bench-parallel-columnar-hash-join: build
    deno run -A experiments/parallel-columnar-query/partitioned_hash_join_bench.ts

bench-record-parallel-columnar-hash-join: build
    JSIMD_JOIN_OUTPUT=experiments/parallel-columnar-query/benchmarks/partitioned-hash-join.json deno run -A experiments/parallel-columnar-query/partitioned_hash_join_bench.ts

bench-parallel-columnar-physical-pipeline: build
    deno run -A experiments/parallel-columnar-query/physical_pipeline_bench.ts

bench-record-parallel-columnar-physical-pipeline: build
    JSIMD_PIPELINE_OUTPUT=experiments/parallel-columnar-query/benchmarks/physical-pipeline.json deno run -A experiments/parallel-columnar-query/physical_pipeline_bench.ts

bench-parallel-columnar-worker-init: build
    deno run -A experiments/parallel-columnar-query/worker_module_init_bench.ts

bench-record-parallel-columnar-worker-init: build
    JSIMD_INIT_OUTPUT=experiments/parallel-columnar-query/benchmarks/worker-module-initialization.json deno run -A experiments/parallel-columnar-query/worker_module_init_bench.ts

bench-parallel-columnar-group-physical-pipeline: build
    deno run -A experiments/parallel-columnar-query/group_physical_pipeline_bench.ts

bench-record-parallel-columnar-group-physical-pipeline: build
    JSIMD_GROUP_PIPELINE_OUTPUT=experiments/parallel-columnar-query/benchmarks/group-physical-pipeline.json deno run -A experiments/parallel-columnar-query/group_physical_pipeline_bench.ts

bench-parallel-columnar-physical-browser: build
    pnpm exec tsc -p experiments/parallel-columnar-query/browser-physical-pipeline/tsconfig.json
    pnpm exec vite build experiments/parallel-columnar-query/browser-physical-pipeline
    deno run -A tools/bench-parallel-columnar-physical-browser.ts

bench-record-parallel-columnar-physical-browser: build
    pnpm exec tsc -p experiments/parallel-columnar-query/browser-physical-pipeline/tsconfig.json
    pnpm exec vite build experiments/parallel-columnar-query/browser-physical-pipeline
    JSIMD_BROWSER_PIPELINE_OUTPUT=experiments/parallel-columnar-query/benchmarks/browser-physical-pipeline.json deno run -A tools/bench-parallel-columnar-physical-browser.ts

bench-parallel-columnar-adaptive-browser: build
    pnpm exec tsc -p experiments/parallel-columnar-query/browser-adaptive-pipeline/tsconfig.json
    pnpm exec vite build experiments/parallel-columnar-query/browser-adaptive-pipeline
    deno run -A tools/bench-parallel-columnar-adaptive-browser.ts

bench-record-parallel-columnar-adaptive-browser: build
    pnpm exec tsc -p experiments/parallel-columnar-query/browser-adaptive-pipeline/tsconfig.json
    pnpm exec vite build experiments/parallel-columnar-query/browser-adaptive-pipeline
    JSIMD_BROWSER_ADAPTIVE_OUTPUT=experiments/parallel-columnar-query/benchmarks/browser-adaptive-pipeline.json deno run -A tools/bench-parallel-columnar-adaptive-browser.ts

bench-parallel-columnar-adaptive-pipeline: build
    deno run -A experiments/parallel-columnar-query/adaptive_pipeline_bench.ts

bench-record-parallel-columnar-adaptive-pipeline: build
    JSIMD_ADAPTIVE_OUTPUT=experiments/parallel-columnar-query/benchmarks/adaptive-pipeline.json deno run -A experiments/parallel-columnar-query/adaptive_pipeline_bench.ts

bench-record-parallel-columnar-group-by: build
    JSIMD_GROUP_OUTPUT=experiments/parallel-columnar-query/benchmarks/group-by.json deno run -A experiments/parallel-columnar-query/group_bench.ts

bench-record-parallel-columnar-log-group-by: build
    JSIMD_GROUP_WORKLOAD=logs JSIMD_GROUP_OUTPUT=experiments/parallel-columnar-query/benchmarks/log-group-by.json deno run -A experiments/parallel-columnar-query/group_bench.ts

bench-parallel-hybrid-query: build
    deno run -A experiments/parallel-hybrid-query/bench.ts

bench-parallel-columnar-selection: build
    deno run -A experiments/parallel-columnar-selection/bench.ts

bench-record-parallel-columnar-selection: build
    JSIMD_SELECTION_OUTPUT=experiments/parallel-columnar-selection/benchmarks/reusable-mask.json deno run -A experiments/parallel-columnar-selection/bench.ts

bench-parallel-bloom-filter: build
    deno run -A experiments/parallel-bloom-filter/bench.ts

bench-record-parallel-bloom-filter: build
    JSIMD_PARALLEL_BLOOM_OUTPUT=experiments/parallel-bloom-filter/benchmarks/worker-local-build.json deno run -A experiments/parallel-bloom-filter/bench.ts

bench-radix-sort-block: build
    deno run -A experiments/radix-sort-block/bench.ts

bench-record-radix-sort-block: build
    JSIMD_RADIX_OUTPUT=experiments/radix-sort-block/benchmarks/u32-u64.json deno run -A experiments/radix-sort-block/bench.ts

bench-parallel-hybrid-topk: build
    deno run -A experiments/parallel-hybrid-query/bench_topk.ts

bench-parallel-hybrid-binary: build
    deno run -A experiments/parallel-hybrid-query/bench_binary.ts

bench-record-parallel-hybrid-binary: build
    JSIMD_BINARY_OUTPUT=experiments/parallel-hybrid-query/benchmarks/binary-rerank.json deno run -A experiments/parallel-hybrid-query/bench_binary.ts

bench-parallel-hybrid-pdx-pruning: build
    deno run -A experiments/parallel-hybrid-query/bench_pdx_block_pruning.ts

bench-record-parallel-hybrid-pdx-pruning: build
    JSIMD_PDX_PRUNING_OUTPUT=experiments/parallel-hybrid-query/benchmarks/pdx-block-pruning.json deno run -A experiments/parallel-hybrid-query/bench_pdx_block_pruning.ts

test-webgpu-vector-search:
    deno test -A --unstable-webgpu experiments/webgpu-vector-search/gpu_index_test.ts

bench-webgpu-vector-search: build
    deno run -A --unstable-webgpu experiments/webgpu-vector-search/bench.ts

bench-record-webgpu-vector-search: build
    JSIMD_WEBGPU_OUTPUT=experiments/webgpu-vector-search/benchmarks/baseline.json deno run -A --unstable-webgpu experiments/webgpu-vector-search/bench.ts

bench-webgpu-vector-search-browser: build
    deno check --unstable-webgpu experiments/webgpu-vector-search/browser-benchmark/src.ts
    pnpm exec vite build experiments/webgpu-vector-search/browser-benchmark
    deno run -A tools/bench-webgpu-vector-search-browser.ts

bench-record-webgpu-vector-search-browser: build
    deno check --unstable-webgpu experiments/webgpu-vector-search/browser-benchmark/src.ts
    pnpm exec vite build experiments/webgpu-vector-search/browser-benchmark
    JSIMD_WEBGPU_BROWSER_OUTPUT=experiments/webgpu-vector-search/benchmarks/chromium.json deno run -A tools/bench-webgpu-vector-search-browser.ts

bench-parallel-columnar-duckdb-browser: build
    pnpm exec tsc -p experiments/parallel-columnar-query/duckdb-comparison/tsconfig.json
    pnpm exec vite build experiments/parallel-columnar-query/duckdb-comparison
    deno run -A tools/bench-parallel-columnar-duckdb-browser.ts

bench-record-parallel-columnar-duckdb-browser: build
    pnpm exec tsc -p experiments/parallel-columnar-query/duckdb-comparison/tsconfig.json
    pnpm exec vite build experiments/parallel-columnar-query/duckdb-comparison
    JSIMD_DUCKDB_OUTPUT_DIR=experiments/parallel-columnar-query/benchmarks deno run -A tools/bench-parallel-columnar-duckdb-browser.ts

bench-parallel-columnar-duckdb-native:
    deno run -A tools/bench-parallel-columnar-duckdb-native.ts

bench-record-parallel-columnar-duckdb-native:
    JSIMD_DUCKDB_NATIVE_OUTPUT_DIR=experiments/parallel-columnar-query/benchmarks deno run -A tools/bench-parallel-columnar-duckdb-native.ts

bench-columnar-schema-indexeddb-browser: build
    pnpm exec tsc -p packages/columnar/fixtures/browser-benchmark/tsconfig.json
    pnpm exec vite build packages/columnar/fixtures/browser-benchmark
    deno run -A tools/bench-columnar-schema-indexeddb-browser.ts

bench-record-columnar-schema-indexeddb-browser: build
    pnpm exec tsc -p packages/columnar/fixtures/browser-benchmark/tsconfig.json
    pnpm exec vite build packages/columnar/fixtures/browser-benchmark
    JSIMD_INDEXEDDB_OUTPUT=packages/columnar/benchmarks/indexeddb-browser.json deno run -A tools/bench-columnar-schema-indexeddb-browser.ts

bench-record-columnar-schema-engine: build
    JSIMD_COLUMNAR_SCHEMA_OUTPUT=packages/columnar/benchmarks/baseline.json deno run -A packages/columnar/benchmarks/record_benchmark.ts

bench-columnar-schema-engine: build
    pnpm exec vitest bench packages/columnar/benchmarks

check-benchmark-results:
    deno run -A tools/check-benchmark-results.ts

check-build-budgets:
    deno run -A tools/check-build-budgets.ts

build-jsimd-package: build
    deno run -A tools/build-package.ts

build-shared-package: build-jsimd-package
    deno run -A tools/build-typescript-package.ts shared

build-moonbit-interop-package: build-jsimd-package
    deno run -A tools/build-typescript-package.ts moonbit-interop

build-columnar-package: build-jsimd-package
    deno run -A tools/build-typescript-package.ts columnar

build-validator-simd:
    wasm-tools strip -a packages/validator/src/simd/kernels.wat -o packages/validator/src/simd/kernels.wasm
    wasm-tools validate --features simd packages/validator/src/simd/kernels.wasm
    wasm-tools print packages/validator/src/simd/kernels.wasm | rg -q 'first_i32_outside|first_u32_outside|first_u8_outside'
    wasm-tools print packages/validator/src/simd/kernels.wasm | rg -q 'first_f32_outside'
    wasm-tools print packages/validator/src/simd/kernels.wasm | rg -q 'first_f64_outside'
    wasm-tools print packages/validator/src/simd/kernels.wasm | rg -q 'f32x4.lt'
    wasm-tools print packages/validator/src/simd/kernels.wasm | rg -q 'f64x2.lt'

build-validator-package: build-validator-simd
    deno run -A tools/build-typescript-package.ts validator

build-validator-compiler-package:
    deno run -A tools/build-typescript-package.ts validator-compiler

build-olap-package: build-jsimd-package build-shared-package build-columnar-package
    deno run -A tools/build-typescript-package.ts olap

build-package: build-shared-package build-moonbit-interop-package build-validator-package build-validator-compiler-package build-columnar-package build-olap-package

memory-profile: build
    node --no-warnings --expose-gc tools/profile-memory.ts

snapshot-transport: build
    deno run -A tools/profile-snapshot-transport.ts

package-smoke: build-package
    deno run -A tools/smoke-package.ts
    deno run -A tools/smoke-moonbit-interop-package.ts
    deno run -A tools/smoke-validator-package.ts
    deno run -A tools/smoke-validator-compiler-package.ts
    deno run -A tools/smoke-olap-package.ts

check-validator-tree-shake:
    pnpm exec tsc -p packages/validator/fixtures/tree-shake/tsconfig.json
    pnpm exec vite build packages/validator/fixtures/tree-shake
    test "$(find packages/validator/fixtures/tree-shake/dist/assets -name '*.js' -exec gzip -c {} \; | wc -c | tr -d ' ')" -le 1000
    pnpm exec tsc -p packages/validator/fixtures/compiled/tsconfig.json
    pnpm exec vite build packages/validator/fixtures/compiled
    test "$(find packages/validator/fixtures/compiled/dist/assets -name '*.js' -exec gzip -c {} \; | wc -c | tr -d ' ')" -le 2250
    pnpm exec tsc -p packages/validator/fixtures/simd/tsconfig.json
    pnpm exec vite build packages/validator/fixtures/simd
    test "$(find packages/validator/fixtures/simd/dist/assets -name '*.js' -exec gzip -c {} \; | wc -c | tr -d ' ')" -le 2750
    rg -q 'data:application/wasm' packages/validator/fixtures/simd/dist/assets/*.js
    ! rg -q 'Expected required property|Expected no additional properties' packages/validator/fixtures/tree-shake/dist/assets/*.js packages/validator/fixtures/compiled/dist/assets/*.js packages/validator/fixtures/simd/dist/assets/*.js

test-validator:
    deno test -A packages/validator/src packages/validator/benchmarks/comparison_contract_test.ts

test-validator-compiler:
    deno test -A packages/validator-compiler/src packages/validator-compiler/benchmarks/validator_accuracy_test.ts packages/validator-compiler/benchmarks/schema_shapes_accuracy_test.ts packages/validator-compiler/benchmarks/schema_size_matrix_test.ts packages/validator-compiler/benchmarks/wasm_library_accuracy_test.ts

test-validator-release:
    deno test -A tools/validator_release_contract_test.ts

# Bump packages/<component> to <version> and prepend the new CHANGELOG.md section (docs/validator-release.md)
release-prepare-validator-package component version:
    node -e 'const fs = process.getBuiltinModule("node:fs"); const [directory, version] = process.argv.slice(1); for (const name of ["package.json", "deno.json"]) { const path = directory + "/" + name; const text = fs.readFileSync(path, "utf8"); const next = text.replace(/"version": "[^"]*"/, () => "\"version\": \"" + version + "\""); if (next === text) throw new Error(path + ": version did not change"); fs.writeFileSync(path, next); }' packages/{{ component }} {{ version }}
    touch packages/{{ component }}/CHANGELOG.md
    GITHUB_TOKEN="${GITHUB_TOKEN:-$(gh auth token)}" npx -y git-cliff@2.14.2 --unreleased --tag {{ component }}-v{{ version }} --tag-pattern '^{{ component }}-v[0-9]' --include-path 'packages/{{ component }}/**' --prepend packages/{{ component }}/CHANGELOG.md

release-check-validator-packages: build-validator-package build-validator-compiler-package
    just test-validator
    just test-validator-compiler
    deno run -A tools/smoke-validator-package.ts
    deno run -A tools/smoke-validator-compiler-package.ts
    just test-validator-release

build-validator-compiler-zod-example: build-validator-compiler-package
    node packages/validator-compiler/dist/cli.js examples/validator-compiler-zod/schema.ts#UserSchema --out examples/validator-compiler-zod/generated/user --javascript

test-validator-compiler-zod-example: build-validator-compiler-zod-example
    pnpm exec tsc -p examples/validator-compiler-zod/tsconfig.json
    node examples/validator-compiler-zod/app.ts
    deno test -A examples/validator-compiler-zod/app_test.ts

check-validator-compiler-zod-example: test-validator-compiler-zod-example
    git diff --exit-code -- examples/validator-compiler-zod/generated

build-validator-compiler-zod-wasm-example: build-validator-compiler-package
    node packages/validator-compiler/dist/cli.js examples/validator-compiler-zod-wasm/schema.ts#TelemetrySchema --out examples/validator-compiler-zod-wasm/generated/telemetry

test-validator-compiler-zod-wasm-example: build-validator-compiler-zod-wasm-example
    wasm-tools validate --features simd examples/validator-compiler-zod-wasm/generated/telemetry.wasm
    wasm-tools print examples/validator-compiler-zod-wasm/generated/telemetry.wasm | rg -q 'f64x2.splat|f64x2.replace_lane|f64x2.ge|f64x2.le|i64x2.all_true'
    test "$(wc -c < examples/validator-compiler-zod-wasm/generated/telemetry.wasm | tr -d ' ')" -le 1150
    test "$(gzip -9 -c examples/validator-compiler-zod-wasm/generated/telemetry.wasm | wc -c | tr -d ' ')" -le 400
    test "$(gzip -9 -c examples/validator-compiler-zod-wasm/generated/telemetry.js | wc -c | tr -d ' ')" -le 800
    pnpm exec tsc -p examples/validator-compiler-zod-wasm/tsconfig.json
    node examples/validator-compiler-zod-wasm/app.ts
    deno test -A examples/validator-compiler-zod-wasm/app_test.ts

check-validator-compiler-zod-wasm-example: test-validator-compiler-zod-wasm-example
    git diff --exit-code -- examples/validator-compiler-zod-wasm/generated

bench-validator: build-validator-simd
    deno bench -A packages/validator/benchmarks

bench-validator-compiler:
    deno bench -A packages/validator-compiler/benchmarks

bench-validator-compiler-wasm:
    deno bench -A packages/validator-compiler/benchmarks/wasm_aot.bench.ts

bench-validator-compiler-wasm-libraries:
    deno bench -A packages/validator-compiler/benchmarks/wasm_library_comparison.bench.ts

bench-validator-only:
    deno bench -A packages/validator-compiler/benchmarks/validator_only.bench.ts packages/validator-compiler/benchmarks/schema_shapes.bench.ts

measure-validator-bundles:
    deno run -A tools/measure-validator-bundles.ts

measure-validator-compiler:
    deno run -A tools/measure-validator-compiler.ts

measure-validator-schema-sizes:
    deno run -A tools/measure-validator-schema-sizes.ts

measure-validator-wasm-comparison:
    deno run -A tools/measure-validator-wasm-comparison.ts

test: build
    deno test -A

bench: build
    deno bench -A

check: test package-smoke check-dynamic-wasm-fusion-bundle-size check-validator-tree-shake check-validator-compiler-zod-example check-validator-compiler-zod-wasm-example
    test "$(find packages/jsimd/dist -name '*_test.js' -o -name '*_test.d.ts' | wc -l | tr -d ' ')" = "0"
    deno fmt --check
    deno lint
    deno run -A tools/check-benchmark-results.ts
    pnpm exec tsc -p experiments/parallel-columnar-query/duckdb-comparison/tsconfig.json
    pnpm exec vite build experiments/parallel-columnar-query/duckdb-comparison
    pnpm exec tsc -p experiments/parallel-columnar-query/browser-physical-pipeline/tsconfig.json
    pnpm exec vite build experiments/parallel-columnar-query/browser-physical-pipeline
    pnpm exec tsc -p experiments/parallel-columnar-query/browser-adaptive-pipeline/tsconfig.json
    pnpm exec vite build experiments/parallel-columnar-query/browser-adaptive-pipeline
    pnpm exec tsc -p experiments/dynamic-wasm-fusion/browser-gemm-tiles/tsconfig.json
    pnpm exec vite build experiments/dynamic-wasm-fusion/browser-gemm-tiles
    deno eval 'const p = JSON.parse(await Deno.readTextFile("packages/jsimd/package.json")); const d = JSON.parse(await Deno.readTextFile("packages/jsimd/deno.json")); if (p.version !== d.version || JSON.stringify(Object.keys(p.exports)) !== JSON.stringify(Object.keys(d.exports))) throw new Error("package.json and deno.json release metadata differ")'
    pnpm exec tsc -p examples/tree-shake-blocked-bloom-filter/tsconfig.json
    pnpm exec vite build examples/tree-shake-blocked-bloom-filter
    test "$(find examples/tree-shake-blocked-bloom-filter/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-blocked-bloom-filter/dist/assets/*.wasm | rg -q 'add_many|may_contain_many|merge|i32x4.all_true'
    ! wasm-tools print examples/tree-shake-blocked-bloom-filter/dist/assets/*.wasm | rg -q 'find_byte|intersection_count|lookup_many|quantile_many|matmul'
    pnpm exec tsc -p examples/tree-shake-blocked-vector-array/tsconfig.json
    pnpm exec vite build examples/tree-shake-blocked-vector-array
    test "$(find examples/tree-shake-blocked-vector-array/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-blocked-vector-array/dist/assets/*.wasm | rg -q 'squared_distance_many|l1_distance_many|inner_product_many|top_k_inner_product|f32x4.abs'
    ! wasm-tools print examples/tree-shake-blocked-vector-array/dist/assets/*.wasm | rg -q 'find_byte|intersection_count|lookup_many|quantile_many|matmul'
    pnpm exec tsc -p examples/tree-shake-ultra-log-log/tsconfig.json
    pnpm exec vite build examples/tree-shake-ultra-log-log
    test "$(find examples/tree-shake-ultra-log-log/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    test "$(find examples/tree-shake-ultra-log-log/dist/assets -name '*worker*.js' | wc -l | tr -d ' ')" = "0"
    wasm-tools print examples/tree-shake-ultra-log-log/dist/assets/*.wasm | rg -q 'add_u32_many|merge_state|i8x16.max_u|v128.bitselect'
    ! wasm-tools print examples/tree-shake-ultra-log-log/dist/assets/*.wasm | rg -q 'find_byte|intersection_count|lookup_many|quantile_many|matmul'
    pnpm exec tsc -p examples/tree-shake-ultra-log-log-parallel/tsconfig.json
    pnpm exec vite build examples/tree-shake-ultra-log-log-parallel
    test "$(find examples/tree-shake-ultra-log-log-parallel/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    test "$(find examples/tree-shake-ultra-log-log-parallel/dist/assets -name '*.js' | wc -l | tr -d ' ')" = "2"
    wasm-tools print examples/tree-shake-ultra-log-log-parallel/dist/assets/*.wasm | rg -q 'add_u32_many|merge_state|i8x16.max_u|v128.bitselect'
    pnpm exec tsc -p examples/tree-shake-columnar/tsconfig.json
    pnpm exec vite build examples/tree-shake-columnar
    test "$(find examples/tree-shake-columnar/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-columnar/dist/assets/*.wasm | rg -q 'scan_i32_between_for|scan_u32_between_for|i32x4.lt_u|scan_u8_eq|gather_i32_for|gather_u8|mask_positions_into|i8x16.popcnt'
    ! wasm-tools print examples/tree-shake-columnar/dist/assets/*.wasm | rg -q 'find_byte|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|lookup_many|quantile_many|lower_bound_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p packages/columnar/fixtures/tree-shake/tsconfig.json
    pnpm exec vite build packages/columnar/fixtures/tree-shake
    test "$(find packages/columnar/fixtures/tree-shake/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    pnpm exec tsc -p packages/olap/fixtures/vite/tsconfig.json
    pnpm exec vite build packages/olap/fixtures/vite
    test "$(find packages/olap/fixtures/vite/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "2"
    test "$(find packages/olap/fixtures/vite/dist/assets -name '*worker*.js' | wc -l | tr -d ' ')" = "1"
    deno run -A tools/test-olap-browser.ts
    pnpm exec tsc -p packages/olap/fixtures/radix-order-u32/tsconfig.json
    pnpm exec vite build packages/olap/fixtures/radix-order-u32
    test "$(find packages/olap/fixtures/radix-order-u32/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    test "$(find packages/olap/fixtures/radix-order-u32/dist/assets -name '*worker*.js' | wc -l | tr -d ' ')" = "0"
    wasm-tools print packages/olap/fixtures/radix-order-u32/dist/assets/*.wasm | rg -q 'sort_u32_pairs|v128.store'
    wasm-tools print packages/columnar/fixtures/tree-shake/dist/assets/*.wasm | rg -q 'scan_i32_between_for|scan_u32_between_for|scan_u8_eq|gather_i32_for|gather_u8|mask_positions_into'
    ! rg -q 'node:fs|node:path' packages/columnar/fixtures/tree-shake/dist/assets/*.js
    pnpm exec tsc -p packages/columnar/fixtures/browser-benchmark/tsconfig.json
    pnpm exec vite build packages/columnar/fixtures/browser-benchmark
    pnpm exec tsc -p examples/tree-shake-binary-vector-index/tsconfig.json
    pnpm exec vite build examples/tree-shake-binary-vector-index
    test "$(find examples/tree-shake-binary-vector-index/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-binary-vector-index/dist/assets/*.wasm | rg -q 'distance_many|i8x16.popcnt'
    ! wasm-tools print examples/tree-shake-binary-vector-index/dist/assets/*.wasm | rg -q 'find_byte|intersection_count|lookup_many|matmul'
    pnpm exec tsc -p examples/tree-shake-adaptive-simd-page-i32/tsconfig.json
    pnpm exec vite build examples/tree-shake-adaptive-simd-page-i32
    test "$(find examples/tree-shake-adaptive-simd-page-i32/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-adaptive-simd-page-i32/dist/assets/*.wasm | rg -q 'scan_between_for|scan_between_raw|scan_between_rle|scan_between_dictionary|scan_between_sparse|gather_sparse|sum_sparse|mask_count'
    ! wasm-tools print examples/tree-shake-adaptive-simd-page-i32/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|lookup_many|quantile_many|lower_bound_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/vite/tsconfig.json
    pnpm exec vite build examples/vite
    pnpm exec tsc -p examples/tree-shake-bytes/tsconfig.json
    pnpm exec vite build examples/tree-shake-bytes
    test "$(find examples/tree-shake-bytes/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-bytes/dist/assets/*.wasm | rg -q 'find_byte'
    ! wasm-tools print examples/tree-shake-bytes/dist/assets/*.wasm | rg -q 'byte_swap32|intersection_count|\(export "dot"'
    pnpm exec tsc -p examples/tree-shake-endian/tsconfig.json
    pnpm exec vite build examples/tree-shake-endian
    test "$(find examples/tree-shake-endian/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-endian/dist/assets/*.wasm | rg -q 'byte_swap32'
    ! wasm-tools print examples/tree-shake-endian/dist/assets/*.wasm | rg -q 'find_byte|intersection_count|\(export "dot"'
    pnpm exec tsc -p examples/tree-shake-elias-fano-sequence/tsconfig.json
    pnpm exec vite build examples/tree-shake-elias-fano-sequence
    test "$(find examples/tree-shake-elias-fano-sequence/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-elias-fano-sequence/dist/assets/*.wasm | rg -q 'build_rank_index|lower_bound_many|decode_into'
    ! wasm-tools print examples/tree-shake-elias-fano-sequence/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|bitmap_and_count|decode_range|lookup_many|quantile_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-flat-hash/tsconfig.json
    pnpm exec vite build examples/tree-shake-flat-hash
    test "$(find examples/tree-shake-flat-hash/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-flat-hash/dist/assets/*.wasm | rg -q 'lookup_many|insert_map_many|rehash_set'
    ! wasm-tools print examples/tree-shake-flat-hash/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-flat-hash-fixed16/tsconfig.json
    pnpm exec vite build examples/tree-shake-flat-hash-fixed16
    test "$(find examples/tree-shake-flat-hash-fixed16/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-flat-hash-fixed16/dist/assets/*.wasm | rg -q 'lookup_many|insert_map_many|i8x16.bitmask'
    ! wasm-tools print examples/tree-shake-flat-hash-fixed16/dist/assets/*.wasm | rg -q 'find_byte|quantile_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-fingerprint-group16/tsconfig.json
    pnpm exec vite build examples/tree-shake-fingerprint-group16
    test "$(find examples/tree-shake-fingerprint-group16/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-fingerprint-group16/dist/assets/*.wasm | rg -q 'match_many|i8x16.bitmask'
    ! wasm-tools print examples/tree-shake-fingerprint-group16/dist/assets/*.wasm | rg -q 'find_byte|intersection_count|lookup_many|quantile_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-f32-vector/tsconfig.json
    pnpm exec vite build examples/tree-shake-f32-vector
    test "$(find examples/tree-shake-f32-vector/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-f32-vector/dist/assets/*.wasm | rg -q 'squared_distance|norm|cosine_similarity|\(export "dot"'
    ! wasm-tools print examples/tree-shake-f32-vector/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|matmul'
    pnpm exec tsc -p examples/tree-shake-f32-fusion/tsconfig.json
    pnpm exec vite build examples/tree-shake-f32-fusion
    test "$(find examples/tree-shake-f32-fusion/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "0"
    rg -q 'WebAssembly.compile' examples/tree-shake-f32-fusion/dist/assets/*.js
    pnpm exec tsc -p examples/tree-shake-i32-array/tsconfig.json
    pnpm exec vite build examples/tree-shake-i32-array
    test "$(find examples/tree-shake-i32-array/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-i32-array/dist/assets/*.wasm | rg -q '\(export "sum"'
    ! wasm-tools print examples/tree-shake-i32-array/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|\(export "dot"'
    pnpm exec tsc -p examples/tree-shake-bitmap/tsconfig.json
    pnpm exec vite build examples/tree-shake-bitmap
    test "$(find examples/tree-shake-bitmap/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-bitmap/dist/assets/*.wasm | rg -q 'intersection_count'
    ! wasm-tools print examples/tree-shake-bitmap/dist/assets/*.wasm | rg -q '\(export "dot"'
    pnpm exec tsc -p examples/tree-shake-bit-matrix/tsconfig.json
    pnpm exec vite build examples/tree-shake-bit-matrix
    test "$(find examples/tree-shake-bit-matrix/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-bit-matrix/dist/assets/*.wasm | rg -q 'boolean_multiply|transpose|v128.any_true'
    ! wasm-tools print examples/tree-shake-bit-matrix/dist/assets/*.wasm | rg -q 'find_byte|lookup_many|quantile_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-bit-histogram32/tsconfig.json
    pnpm exec vite build examples/tree-shake-bit-histogram32
    test "$(find examples/tree-shake-bit-histogram32/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-bit-histogram32/dist/assets/*.wasm | rg -q 'i8x16.swizzle|i8x16.shr_u|i32x4.extend_low_i16x8_u'
    ! wasm-tools print examples/tree-shake-bit-histogram32/dist/assets/*.wasm | rg -q 'find_byte|lookup_many|quantile_many|matmul'
    pnpm exec tsc -p examples/tree-shake-byte-key-flat-hash/tsconfig.json
    pnpm exec vite build examples/tree-shake-byte-key-flat-hash
    test "$(find examples/tree-shake-byte-key-flat-hash/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-byte-key-flat-hash/dist/assets/*.wasm | rg -q 'lookup_many|insert_map_many|i8x16.bitmask'
    ! wasm-tools print examples/tree-shake-byte-key-flat-hash/dist/assets/*.wasm | rg -q 'find_byte|quantile_many|boolean_multiply|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-bit-sliced-column/tsconfig.json
    pnpm exec vite build examples/tree-shake-bit-sliced-column
    test "$(find examples/tree-shake-bit-sliced-column/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-bit-sliced-column/dist/assets/*.wasm | rg -q 'scan_eq|scan_between|mask_count'
    ! wasm-tools print examples/tree-shake-bit-sliced-column/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|lookup_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-matrix2d/tsconfig.json
    pnpm exec vite build examples/tree-shake-matrix2d
    test "$(find examples/tree-shake-matrix2d/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-matrix2d/dist/assets/*.wasm | rg -q 'matmul'
    ! wasm-tools print examples/tree-shake-matrix2d/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|\(export "dot"'
    pnpm exec tsc -p examples/tree-shake-matrix3d/tsconfig.json
    pnpm exec vite build examples/tree-shake-matrix3d
    test "$(find examples/tree-shake-matrix3d/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-matrix3d/dist/assets/*.wasm | rg -q 'batched_matmul'
    ! wasm-tools print examples/tree-shake-matrix3d/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-rank-select-bit-vector/tsconfig.json
    pnpm exec vite build examples/tree-shake-rank-select-bit-vector
    test "$(find examples/tree-shake-rank-select-bit-vector/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-rank-select-bit-vector/dist/assets/*.wasm | rg -q 'build_rank_index|select1|select0|rank0_many|next0|prev0'
    ! wasm-tools print examples/tree-shake-rank-select-bit-vector/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-roaring-bitmap/tsconfig.json
    pnpm exec vite build examples/tree-shake-roaring-bitmap
    test "$(find examples/tree-shake-roaring-bitmap/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-roaring-bitmap/dist/assets/*.wasm | rg -q 'bitmap_and_count|bitmap_or_into|bitmap_xor_into|bitmap_and_not_into|array_bitmap_and_into'
    ! wasm-tools print examples/tree-shake-roaring-bitmap/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-shared-buffer/tsconfig.json
    pnpm exec vite build examples/tree-shake-shared-buffer
    test "$(find examples/tree-shake-shared-buffer/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools validate --features threads,simd examples/tree-shake-shared-buffer/dist/assets/*.wasm
    wasm-tools print examples/tree-shake-shared-buffer/dist/assets/*.wasm | rg -q 'copy_bytes|reduce_shards_or|reduce_shards_and|reduce_shards_sum_u32|v128.or|v128.and|i32x4.add|i32x4.splat|v128.load|shared'
    node --no-warnings tools/test-shared-buffer-node-workers.ts
    deno run -A tools/test-shared-buffer-browser.ts
    pnpm exec tsc -p examples/multithread-vector-search/tsconfig.json
    pnpm exec vite build examples/multithread-vector-search
    test "$(find examples/multithread-vector-search/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "2"
    find examples/multithread-vector-search/dist/assets -name '*.wasm' -exec wasm-tools validate --features threads,simd {} \;
    find examples/multithread-vector-search/dist/assets -name '*.wasm' -exec wasm-tools print {} \; | rg -q 'copy_bytes|reduce_shards_or|shared'
    find examples/multithread-vector-search/dist/assets -name '*.wasm' -exec wasm-tools print {} \; | rg -q 'squared_distance_many|top_k|f32x4'
    pnpm exec tsc -p examples/tree-shake-static-mphf-u32/tsconfig.json
    pnpm exec vite build examples/tree-shake-static-mphf-u32
    test "$(find examples/tree-shake-static-mphf-u32/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-static-mphf-u32/dist/assets/*.wasm | rg -q 'lookup_many|i32x4.mul'
    ! wasm-tools print examples/tree-shake-static-mphf-u32/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|decode_range|quantile_many|lower_bound_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-packed-delta-uint32-list/tsconfig.json
    pnpm exec vite build examples/tree-shake-packed-delta-uint32-list
    test "$(find examples/tree-shake-packed-delta-uint32-list/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-packed-delta-uint32-list/dist/assets/*.wasm | rg -q 'decode_range|intersect_into'
    ! wasm-tools print examples/tree-shake-packed-delta-uint32-list/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|build_rank_index|bitmap_and_count|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-wavelet-matrix-uint16/tsconfig.json
    pnpm exec vite build examples/tree-shake-wavelet-matrix-uint16
    test "$(find examples/tree-shake-wavelet-matrix-uint16/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-wavelet-matrix-uint16/dist/assets/*.wasm | rg -q 'access_many|rank_many|quantile_many|count_lt'
    ! wasm-tools print examples/tree-shake-wavelet-matrix-uint16/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|bitmap_and_count|decode_range|lookup_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-wavelet-matrix-uint32/tsconfig.json
    pnpm exec vite build examples/tree-shake-wavelet-matrix-uint32
    test "$(find examples/tree-shake-wavelet-matrix-uint32/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-wavelet-matrix-uint32/dist/assets/*.wasm | rg -q 'access_many|rank_many|quantile_many|count_lt'
    ! wasm-tools print examples/tree-shake-wavelet-matrix-uint32/dist/assets/*.wasm | rg -q 'find_byte|byte_swap32|intersection_count|batched_matmul|bitmap_and_count|decode_range|lookup_many|\(export "dot"|\(export "matmul"'
    pnpm exec tsc -p examples/tree-shake-wavelet-matrix-uint8/tsconfig.json
    pnpm exec vite build examples/tree-shake-wavelet-matrix-uint8
    test "$(find examples/tree-shake-wavelet-matrix-uint8/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-wavelet-matrix-uint8/dist/assets/*.wasm | rg -q 'access_many|rank_many|quantile_many'
    pnpm exec tsc -p examples/tree-shake-fm-index-bytes/tsconfig.json
    pnpm exec vite build examples/tree-shake-fm-index-bytes
    test "$(find examples/tree-shake-fm-index-bytes/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-fm-index-bytes/dist/assets/*.wasm | rg -q 'count_many|i8x16.popcnt'
    pnpm exec tsc -p examples/tree-shake-compressed-string-table/tsconfig.json
    pnpm exec vite build examples/tree-shake-compressed-string-table
    test "$(find examples/tree-shake-compressed-string-table/dist/assets -name '*.wasm' | wc -l | tr -d ' ')" = "1"
    wasm-tools print examples/tree-shake-compressed-string-table/dist/assets/*.wasm | rg -q 'equals_many|i8x16.bitmask'
    deno run -A tools/check-build-budgets.ts
