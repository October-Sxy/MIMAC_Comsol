function out = model
% MicroMEGAS_Comsol_Garfield_MIMAC_2x2mesh.m
% COMSOL 6.4 + LiveLink for MATLAB
% 3D Micromegas：MIMAC 512 µm gap / 30 mbar C4H10+CHF3
% XY 方向各 2 根交叉丝，中心 1 个完整网孔
% 丝伸出后用 Intersection 裁剪，使几何外包 = 2*pitch
% 无 PCB；X/Y 丝共面穿插，无 Z 向错位
% 导出：mesh.mphtxt, potential.txt, dielectrics.dat, .mph

import com.comsol.model.*
import com.comsol.model.util.*

%% ===================== 0. 初始化 =====================
model = ModelUtil.create('Model');
model.modelPath(pwd);
model.label('MIMAC_512um_30mbar_2x2mesh_noPCB_interpenetrating.mph');

model.component.create('comp1', true);
comp = model.component('comp1');

%% ===================== 1. 参数（mm, V） =====================
mesh_pitch   = 25.4/325;   % 网格节距 ~0.07815 mm (78 µm, 325 LPI)
wire_radius  = 0.0125;     % 丝半径 12.5 µm (直径 25 µm)
gap          = 0.512;      % 放大间隙 512 µm
drift_length = 1;          % 漂移区长度 1 mm（用于导出 Garfield 场图）

cu_thickness      = 0.035;  % 阳极铜层 35 µm
cathode_thickness = 0.006;  % 阴极 6 µm

% --- 电场 ---
E_amp   = 1000;   % V/mm = 10 kV/cm
E_drift = 8.6;    % V/mm = 86 V/cm

V_anode   = 0;
V_mesh    = V_anode - E_amp * gap;            % -512 V
V_cathode = V_mesh - E_drift * drift_length;  % -520.6 V

z_mesh    = gap;
z_cathode = gap + drift_length;

% --- XY：2x2 根丝，中心 1 个孔 ---
n_wires_x = 2;
n_wires_y = 2;
wire_pos_x = (-(n_wires_x-1)/2 : (n_wires_x-1)/2) * mesh_pitch; % [-p/2, +p/2]
wire_pos_y = (-(n_wires_y-1)/2 : (n_wires_y-1)/2) * mesh_pitch; % [-p/2, +p/2]

% 丝明显伸出计算域，随后与气体块 Intersection 裁平
wire_length_x = 2.5 * mesh_pitch;
wire_length_y = 2.5 * mesh_pitch;

% 计算域严格 = 2*pitch，满足 Garfield++ 镜像周期性
Lx = 2 * mesh_pitch;
Ly = 2 * mesh_pitch;

% --- X/Y 丝共面穿插：Z 向无错位 ---
weave_offset = 0;
z_wire_y = z_mesh;
z_wire_x = z_mesh;

wire_z_min = z_mesh - wire_radius;
wire_z_max = z_mesh + wire_radius;

fprintf('V_anode=%.3f V, V_mesh=%.3f V, V_cathode=%.3f V\n', ...
        V_anode, V_mesh, V_cathode);
fprintf('Lx=%.5f mm, Ly=%.5f mm, wire_length=%.5f mm\n', ...
        Lx, Ly, wire_length_x);
fprintf('wire_pos_x=%s\n', mat2str(wire_pos_x));
fprintf('wire_pos_y=%s\n', mat2str(wire_pos_y));
fprintf('z_wire_y=%.4f mm, z_wire_x=%.4f mm, weave_offset=%.4f mm\n', ...
        z_wire_y, z_wire_x, weave_offset);

%% ===================== 2. 3D 几何 =====================
g = comp.geom.create('geom1', 3);
g.lengthUnit('mm');
g.repairTol(1e-8);

% 阳极铜层（最底部，无 PCB）
g.create('blk_anode', 'Block');
g.feature('blk_anode').set('size', {num2str(Lx), num2str(Ly), num2str(cu_thickness)});
g.feature('blk_anode').set('pos', ...
    {num2str(-Lx/2), num2str(-Ly/2), num2str(-cu_thickness)});

% 气体块：同时作为裁剪丝的“模具”
g.create('blk_gas', 'Block');
g.feature('blk_gas').set('size', {num2str(Lx), num2str(Ly), num2str(gap + drift_length)});
g.feature('blk_gas').set('pos', {num2str(-Lx/2), num2str(-Ly/2), '0'});

wire_tags = {};

% --- Y 向丝：位于 x = ±p/2，沿 Y 轴，明显伸出 Y 边界 ---
for i = 1:numel(wire_pos_x)
    x_i = wire_pos_x(i);
    tag_cyl = sprintf('cyl_y_%d', i);
    tag_rot = sprintf('rot_y_%d', i);
    tag_mov = sprintf('mov_y_%d', i);

    g.create(tag_cyl, 'Cylinder');
    g.feature(tag_cyl).set('r', num2str(wire_radius));
    g.feature(tag_cyl).set('h', num2str(wire_length_y));
    g.feature(tag_cyl).set('pos', {'0', '0', num2str(-wire_length_y/2)});

    g.create(tag_rot, 'Rotate');
    g.feature(tag_rot).set('rot', '90');
    g.feature(tag_rot).set('axis', {'1', '0', '0'});
    g.feature(tag_rot).selection('input').set({tag_cyl});

    g.create(tag_mov, 'Move');
    g.feature(tag_mov).set('displx', num2str(x_i));
    g.feature(tag_mov).set('disply', '0');
    g.feature(tag_mov).set('displz', num2str(z_wire_y));
    g.feature(tag_mov).selection('input').set({tag_rot});

    wire_tags{end+1} = tag_mov; %#ok<AGROW>
end

% --- X 向丝：位于 y = ±p/2，沿 X 轴，明显伸出 X 边界 ---
for j = 1:numel(wire_pos_y)
    y_j = wire_pos_y(j);
    tag_cyl = sprintf('cyl_x_%d', j);
    tag_rot = sprintf('rot_x_%d', j);
    tag_mov = sprintf('mov_x_%d', j);

    g.create(tag_cyl, 'Cylinder');
    g.feature(tag_cyl).set('r', num2str(wire_radius));
    g.feature(tag_cyl).set('h', num2str(wire_length_x));
    g.feature(tag_cyl).set('pos', {'0', '0', num2str(-wire_length_x/2)});

    g.create(tag_rot, 'Rotate');
    g.feature(tag_rot).set('rot', '90');
    g.feature(tag_rot).set('axis', {'0', '1', '0'});
    g.feature(tag_rot).selection('input').set({tag_cyl});

    g.create(tag_mov, 'Move');
    g.feature(tag_mov).set('displx', '0');
    g.feature(tag_mov).set('disply', num2str(y_j));
    g.feature(tag_mov).set('displz', num2str(z_wire_x));
    g.feature(tag_mov).selection('input').set({tag_rot});

    wire_tags{end+1} = tag_mov; %#ok<AGROW>
end

% 合并所有交叉丝（共面穿插，内部边界移除）
g.create('uni_wire', 'Union');
g.feature('uni_wire').set('intbnd', false);
g.feature('uni_wire').selection('input').set(wire_tags);

% Intersection 只有一个 input：把要相交的对象全部放进去。
% input2 只属于 Difference（被减对象 / 减去的对象），Intersection 没有该属性。
% keep=true：保留 blk_gas（整块气体）和裁剪后的丝；下一步再删掉未裁剪的 uni_wire。
g.create('int_wire', 'Intersection');
g.feature('int_wire').set('intbnd', false);
g.feature('int_wire').set('keep', true);
g.feature('int_wire').selection('input').set({'uni_wire' 'blk_gas'});

% 删除原始未裁剪的丝（对象选择，与 GEM 示例里 del11 相同，先 init 再 set）
g.create('del_wire_orig', 'Delete');
g.feature('del_wire_orig').selection('input').init;
g.feature('del_wire_orig').selection('input').set({'uni_wire'});

% 阴极
g.create('blk_cathode', 'Block');
g.feature('blk_cathode').set('size', {num2str(Lx), num2str(Ly), num2str(cathode_thickness)});
g.feature('blk_cathode').set('pos', ...
    {num2str(-Lx/2), num2str(-Ly/2), num2str(z_cathode)});

g.feature('fin').set('repairtol', '1e-8');
g.run;
fprintf('3D 几何完成：丝伸出后与气体块 Intersection，外包严格 2*pitch。\n');

%% ===================== 3. 域选择 =====================
tol = 0.001; % mm

box_anode = [-Lx/2-tol, Lx/2+tol; ...
             -Ly/2-tol, Ly/2+tol; ...
             -cu_thickness-tol, 0+tol];

box_cathode = [-Lx/2-tol, Lx/2+tol; ...
               -Ly/2-tol, Ly/2+tol; ...
               z_cathode-tol, z_cathode+cathode_thickness+tol];

box_gas_all = [-Lx/2-tol, Lx/2+tol; ...
               -Ly/2-tol, Ly/2+tol; ...
               0-tol, z_cathode+tol];

box_wire = [-Lx/2-tol, Lx/2+tol; ...
            -Ly/2-tol, Ly/2+tol; ...
            wire_z_min-tol, wire_z_max+tol];

dom_anode   = mphselectbox(model, 'geom1', box_anode,   'domain');
dom_cathode = mphselectbox(model, 'geom1', box_cathode, 'domain');
dom_gas_all = mphselectbox(model, 'geom1', box_gas_all, 'domain');
dom_wire    = mphselectbox(model, 'geom1', box_wire,    'domain');

if iscell(dom_anode),   dom_anode   = cell2mat(dom_anode(:)');   end
if iscell(dom_cathode), dom_cathode = cell2mat(dom_cathode(:)'); end
if iscell(dom_gas_all), dom_gas_all = cell2mat(dom_gas_all(:)'); end
if iscell(dom_wire),    dom_wire    = cell2mat(dom_wire(:)');    end

dom_anode   = unique(double(dom_anode(:)'));
dom_cathode = unique(double(dom_cathode(:)'));
dom_gas_all = unique(double(dom_gas_all(:)'));
dom_wire    = unique(double(dom_wire(:)'));

other_domains = unique([dom_wire(:); dom_cathode(:); dom_anode(:)])';
dom_gas = setdiff(dom_gas_all, other_domains);

fprintf('dom_anode=%s\n', mat2str(dom_anode));
fprintf('dom_cathode=%s\n', mat2str(dom_cathode));
fprintf('dom_gas_all=%s\n', mat2str(dom_gas_all));
fprintf('dom_wire=%s\n', mat2str(dom_wire));
fprintf('dom_gas=%s\n', mat2str(dom_gas));

if isempty(dom_gas) || isempty(dom_anode) || isempty(dom_wire) || ...
   isempty(dom_cathode)
    error('域选择为空，请检查几何/选择盒。');
end

%% ===================== 4. 材料 =====================
mat_gas = comp.material.create('mat_gas', 'Common');
mat_gas.label('MIMAC_Gas_30mbar');
mat_gas.selection.set(dom_gas);
mat_gas.propertyGroup('def').set('relpermittivity', ...
    {'1','0','0','0','1','0','0','0','1'});

mat_cu = comp.material.create('mat_cu', 'Common');
mat_cu.label('Copper');
cu_domains = unique([dom_anode(:); dom_cathode(:)])';
mat_cu.selection.set(cu_domains);
mat_cu.propertyGroup('def').set('relpermittivity', ...
    {'1','0','0','0','1','0','0','0','1'});
mat_cu.propertyGroup('def').set('electricconductivity', ...
    {'5.998e7[S/m]','0','0','0','5.998e7[S/m]','0','0','0','5.998e7[S/m]'});

mat_inox = comp.material.create('mat_inox', 'Common');
mat_inox.label('StainlessSteel_Mesh');
mat_inox.selection.set(dom_wire);
mat_inox.propertyGroup('def').set('relpermittivity', ...
    {'1','0','0','0','1','0','0','0','1'});
mat_inox.propertyGroup('def').set('electricconductivity', ...
    {'1.4e6[S/m]','0','0','0','1.4e6[S/m]','0','0','0','1.4e6[S/m]'});

%% ===================== 5. 静电场 =====================
es = comp.physics.create('es', 'Electrostatics', 'geom1');

bnd_anode   = mphgetadj(model, 'geom1', 'boundary', 'domain', dom_anode);
bnd_wire    = mphgetadj(model, 'geom1', 'boundary', 'domain', dom_wire);
bnd_cathode = mphgetadj(model, 'geom1', 'boundary', 'domain', dom_cathode);

if iscell(bnd_anode),   bnd_anode   = cell2mat(bnd_anode(:)');   end
if iscell(bnd_wire),    bnd_wire    = cell2mat(bnd_wire(:)');    end
if iscell(bnd_cathode), bnd_cathode = cell2mat(bnd_cathode(:)'); end

bnd_anode   = unique(double(bnd_anode(:)'));
bnd_wire    = unique(double(bnd_wire(:)'));
bnd_cathode = unique(double(bnd_cathode(:)'));

es.create('pot_anode', 'ElectricPotential', 2);
es.feature('pot_anode').selection.set(bnd_anode);
es.feature('pot_anode').set('V0', num2str(V_anode));

es.create('pot_mesh', 'ElectricPotential', 2);
es.feature('pot_mesh').selection.set(bnd_wire);
es.feature('pot_mesh').set('V0', num2str(V_mesh));

es.create('pot_cathode', 'ElectricPotential', 2);
es.feature('pot_cathode').selection.set(bnd_cathode);
es.feature('pot_cathode').set('V0', num2str(V_cathode));

%% ===================== 6. 网格（金属粗、气体细） =====================
mesh = comp.mesh.create('mesh1');
mesh.feature('size').set('custom', true);
mesh.feature('size').set('hmax', 0.025);
mesh.feature('size').set('hmin', 0.001);
mesh.feature('size').set('hgrad', 1.3);

mesh.create('ftet1', 'FreeTet');

mesh.feature('ftet1').create('size_gas', 'Size');
mesh.feature('ftet1').feature('size_gas').selection.geom('geom1', 3);
mesh.feature('ftet1').feature('size_gas').selection.set(dom_gas);
mesh.feature('ftet1').feature('size_gas').set('custom', true);
mesh.feature('ftet1').feature('size_gas').set('hmax', 0.010);
mesh.feature('ftet1').feature('size_gas').set('hmin', 0.001);
mesh.feature('ftet1').feature('size_gas').set('hgrad', 1.2);

mesh.feature('ftet1').create('size_wire', 'Size');
mesh.feature('ftet1').feature('size_wire').selection.geom('geom1', 3);
mesh.feature('ftet1').feature('size_wire').selection.set(dom_wire);
mesh.feature('ftet1').feature('size_wire').set('custom', true);
mesh.feature('ftet1').feature('size_wire').set('hmax', 0.020);
mesh.feature('ftet1').feature('size_wire').set('hmin', 0.005);
mesh.feature('ftet1').feature('size_wire').set('hgrad', 1.5);

metal_domains = unique([dom_anode(:); dom_cathode(:)])';
mesh.feature('ftet1').create('size_metal', 'Size');
mesh.feature('ftet1').feature('size_metal').selection.geom('geom1', 3);
mesh.feature('ftet1').feature('size_metal').selection.set(metal_domains);
mesh.feature('ftet1').feature('size_metal').set('custom', true);
mesh.feature('ftet1').feature('size_metal').set('hmax', 0.020);
mesh.feature('ftet1').feature('size_metal').set('hmin', 0.005);
mesh.feature('ftet1').feature('size_metal').set('hgrad', 1.5);

mesh.run;
fprintf('3D 网格完成（气体细、金属粗）。\n');

%% ===================== 7. 求解 =====================
std = model.study.create('std1');
std.create('stat', 'Stationary');

sol = model.sol.create('sol1');
sol.study('std1');
sol.create('st1', 'StudyStep');
sol.create('v1', 'Variables');
sol.create('s1', 'Stationary');
sol.feature('s1').create('fc1', 'FullyCoupled');
sol.runAll;
fprintf('静电场求解完成。\n');

%% ===================== 8. 导出 Garfield++ =====================
model.result.export.create('mesh1', 'Mesh');
model.result.export('mesh1').set('filename', fullfile(pwd, 'mesh.mphtxt'));
model.result.export('mesh1').set('type3D', 'mphascii');

model.result.export.create('data1', 'Data');
model.result.export('data1').set('descr', {'Electric potential'});
model.result.export('data1').set('expr', {'V'});
model.result.export('data1').set('filename', fullfile(pwd, 'potential.txt'));
model.result.export('data1').set('lagorder', '2');
model.result.export('data1').set('fullprec', false);
model.result.export('data1').set('resolution', 'custom');
model.result.export('data1').set('unit', {'V'});

model.result.export('mesh1').run;
model.result.export('data1').run;

%% ===================== 9. dielectrics.dat =====================
dom_map = [
    dom_gas(:),      0 * ones(numel(dom_gas),1);
    dom_anode(:),    2 * ones(numel(dom_anode),1);
    dom_wire(:),     2 * ones(numel(dom_wire),1);
    dom_cathode(:),  2 * ones(numel(dom_cathode),1)
];
dom_map = sortrows(dom_map, 1);

fid = fopen(fullfile(pwd, 'dielectrics.dat'), 'w');
if fid ~= -1
    fprintf(fid, '3\n');
    fprintf(fid, '1\n');
    fprintf(fid, '4\n');
    fprintf(fid, '1e10\n');
    fprintf(fid, '%d\n', size(dom_map, 1));
    for k = 1:size(dom_map, 1)
        fprintf(fid, '%d %d\n', dom_map(k,1), dom_map(k,2));
    end
    fclose(fid);
end

try
    mphsave(model, fullfile(pwd, 'MicroMEGAS_Comsol_Garfield.mph'));
    fprintf('已保存 .mph\n');
catch
end

fprintf('已导出 mesh.mphtxt, potential.txt, dielectrics.dat（丝伸出后 Intersection 裁剪，外包=2*pitch）\n');
out = model;
end