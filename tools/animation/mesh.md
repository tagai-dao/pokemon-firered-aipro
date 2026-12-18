# 蒙皮与穿插检查

在 tools/animation 目录运行

    python3 mesh_weights.py
    python3 mesh_test.py
    /Applications/Blender.app/Contents/MacOS/Blender -b -t 4 --disable-autoexec --python-exit-code 1 -P mesh_contact.py

mesh_weights.json 按文件记录实际被挂载的蒙皮节点。相同权重、关节访问器和关节数的组合只统计一次。检查四通道浮点权重、总和误差（阈值 1e-5）、有限性、非负性和关节索引。数值合规仍可能有不恰当的骨骼影响范围。只支持当前项目的单组非稀疏内嵌数据。

    python3 mesh_weights.py --normalize input.glb review.glb

仅在有总和偏差时按比例归一化并独占创建副本。零权重、越界索引和负权重需人工复核。不要直接用副本替换正式文件。

mesh_contacts.json 对 out 中每个 Blender 工程在完整时间范围逐帧取世界空间变形网格，按三角形索引对排除共享顶点和起始帧已有的重叠，统计连续至少三帧的新重叠。top 每项依次为两个物体名、双方三角面编号、连续帧数。需固定拓扑。静态穿插、完全包含、帧间短暂穿插可能漏报，接缝、装饰和有意连接的部件可能误报。优先复核长期出现且远离连接点的候选，禁止根据计数自动删除面或修改权重。
