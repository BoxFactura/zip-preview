require 'minitest/autorun'
require 'tmpdir'
require 'fileutils'
require 'open3'
require 'securerandom'

class TestBxfzip < Minitest::Test
  def setup
    local_tmp = File.expand_path('../tmp', __dir__)
    FileUtils.mkdir_p(local_tmp)
    @test_dir = Dir.mktmpdir('bxfzip_test', local_tmp)
    @zip_file = File.join(@test_dir, 'test.zip')
    @bxfzip_bin = File.expand_path('../bin/bxfzip', __dir__)
  end

  def teardown
    FileUtils.rm_rf(@test_dir)
  end

  def bxfzip(*args)
    _out, err, status = Open3.capture3(@bxfzip_bin, *args)
    [status.success?, err]
  end

  def zip_entries(zip_file = @zip_file)
    `unzip -Z1 #{zip_file}`.lines.map(&:chomp)
  end

  def create_random_txt_file(dir, name)
    file_path = File.join(dir, "#{name}.txt")
    File.write(file_path, "#{name}: #{SecureRandom.hex(10)}")
    file_path
  end

  def write_batch(name, root_files: [], pdf_files: [])
    dir = File.join(@test_dir, name)
    FileUtils.mkdir_p(File.join(dir, 'pdf'))
    root_files.each { |file| File.write(File.join(dir, file), "#{file}\n" * 50) }
    pdf_files.each { |file| File.write(File.join(dir, 'pdf', file), "#{file}\n" * 50) }
    dir
  end

  def count_files_in_zip(zip_file)
    output = `unzip -l #{zip_file}`
    # Count files (excluding directories and header/footer lines)
    output.lines.count { |line| line.match?(/^\s+\d+\s+\d{4}-\d{2}-\d{2}/) }
  end

  def test_create_append_and_delete_files
    # Create first batch directory with 10 files
    batch1_dir = File.join(@test_dir, 'batch1')
    Dir.mkdir(batch1_dir)

    # Using Rick and Morty (franchise #15)
    batch1_files = %w[rick morty summer beth jerry birdperson squanchy meeseeks unity pickle]
    batch1_files.each { |name| create_random_txt_file(batch1_dir, name) }

    # Zip first batch (should have 10 files)
    system("#{@bxfzip_bin} -z #{@zip_file} -p #{batch1_dir}")
    assert_equal 10, count_files_in_zip(@zip_file), "Expected 10 files after first zip"

    # Create second batch directory with 10 files
    batch2_dir = File.join(@test_dir, 'batch2')
    Dir.mkdir(batch2_dir)

    # Using more Rick and Morty characters
    batch2_files = %w[morty_jr snuffles scary_terry mr_poopybutthole noob_noob birdperson_jr gearhead revolio toxic_rick tiny_rick]
    batch2_files.each { |name| create_random_txt_file(batch2_dir, name) }

    # Append second batch (should have 20 files)
    system("#{@bxfzip_bin} -z #{@zip_file} -p #{batch2_dir}")
    assert_equal 20, count_files_in_zip(@zip_file), "Expected 20 files after appending second batch"

    # Create third batch directory with 10 files
    batch3_dir = File.join(@test_dir, 'batch3')
    Dir.mkdir(batch3_dir)

    # Even more Rick and Morty characters
    batch3_files = %w[cronenberg president_morty simple_rick tall_morty cop_rick cop_morty fascist_morty arthricia citadel_rick slow_rick]
    batch3_files.each { |name| create_random_txt_file(batch3_dir, name) }

    # Append third batch AND delete 3 files in one command
    files_to_delete = ['rick.txt', 'morty.txt', 'summer.txt']
    system("#{@bxfzip_bin} -z #{@zip_file} -p #{batch3_dir} -d #{files_to_delete.join(' ')}")

    # Should have 27 files (30 - 3)
    assert_equal 27, count_files_in_zip(@zip_file), "Expected 27 files after deleting 3 files"
  end

  # Ghostbusters (franchise #21)
  def test_last_entry_is_deleted_and_re_appended_at_the_end_on_every_batch
    csv = File.join(@test_dir, 'map.csv')
    File.write(csv, "1,venkman\n2,stantz\n3,spengler\n")
    batch1 = write_batch('batch1', root_files: ['facturas.xlsx'], pdf_files: ['venkman.pdf'])
    batch2 = write_batch('batch2', pdf_files: ['stantz.pdf'])
    batch3 = write_batch('batch3', pdf_files: ['spengler.pdf'])

    assert bxfzip('-z', @zip_file, '-p', batch1, '--last', csv, '.bxfdata').first
    assert_equal ['facturas.xlsx', 'pdf/venkman.pdf', '.bxfdata'], zip_entries

    assert bxfzip('-z', @zip_file, '-d', '.bxfdata', '-p', batch2, '--last', csv, '.bxfdata').first
    assert_equal ['facturas.xlsx', 'pdf/venkman.pdf', 'pdf/stantz.pdf', '.bxfdata'], zip_entries

    assert bxfzip('-z', @zip_file, '-d', '.bxfdata', '-p', batch3).first
    assert_equal ['facturas.xlsx', 'pdf/venkman.pdf', 'pdf/stantz.pdf', 'pdf/spengler.pdf'], zip_entries
    assert system('unzip', '-tqq', @zip_file)

    fresh_zip = File.join(@test_dir, 'fresh.zip')
    fresh = write_batch('fresh', root_files: ['facturas.xlsx'], pdf_files: ['venkman.pdf', 'stantz.pdf', 'spengler.pdf'])
    assert bxfzip('-z', fresh_zip, '-p', fresh).first
    assert_equal File.size(fresh_zip), File.size(@zip_file), 'deleting the last entry must truncate, leaving no dead bytes'
  end

  def test_legacy_archive_with_bxfdata_in_the_middle_is_not_compacted
    csv = File.join(@test_dir, 'map.csv')
    File.write(csv, "1,zeddemore\n2,melnitz\n3,barrett\n")
    assert bxfzip('-z', @zip_file, '-p', write_batch('legacy_a', root_files: ['.bxfdata'])).first
    assert bxfzip('-z', @zip_file, '-p', write_batch('legacy_b', root_files: ['facturas.xlsx'], pdf_files: ['zeddemore.pdf'])).first
    assert_equal ['.bxfdata', 'facturas.xlsx', 'pdf/zeddemore.pdf'], zip_entries

    assert bxfzip('-z', @zip_file, '-d', '.bxfdata', '-p', write_batch('batch2', pdf_files: ['melnitz.pdf']), '--last', csv, '.bxfdata').first
    assert_equal ['facturas.xlsx', 'pdf/zeddemore.pdf', 'pdf/melnitz.pdf', '.bxfdata'], zip_entries
    assert system('unzip', '-tqq', @zip_file)

    assert bxfzip('-z', @zip_file, '-d', '.bxfdata', '-p', write_batch('batch3', pdf_files: ['barrett.pdf'])).first
    assert_equal ['facturas.xlsx', 'pdf/zeddemore.pdf', 'pdf/melnitz.pdf', 'pdf/barrett.pdf'], zip_entries
    assert system('unzip', '-tqq', @zip_file)

    fresh_zip = File.join(@test_dir, 'fresh.zip')
    fresh = write_batch('fresh', root_files: ['facturas.xlsx'], pdf_files: ['zeddemore.pdf', 'melnitz.pdf', 'barrett.pdf'])
    assert bxfzip('-z', fresh_zip, '-p', fresh).first
    assert_operator File.size(@zip_file), :>, File.size(fresh_zip), 'the legacy .bxfdata bytes stay in place instead of compacting the archive'
  end

  def test_deleting_a_missing_entry_is_only_a_notice
    assert bxfzip('-z', @zip_file, '-p', write_batch('batch1', pdf_files: ['slimer.pdf'])).first

    ok, err = bxfzip('-z', @zip_file, '-d', 'gozer.pdf')

    assert ok
    assert_equal "'gozer.pdf' is not in the archive, nothing to delete\n", err
    assert_equal ['pdf/slimer.pdf'], zip_entries
  end

  def test_appending_does_not_rewrite_the_central_directory_per_file
    big = File.join(@test_dir, 'big')
    Dir.mkdir(big)
    10_000.times { |i| File.write(File.join(big, "staypuft-#{i}.txt"), i.to_s) }
    add = File.join(@test_dir, 'add')
    Dir.mkdir(add)
    300.times { |i| File.write(File.join(add, "zuul-#{i}.txt"), i.to_s) }
    assert bxfzip('-z', @zip_file, '-p', big).first

    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert bxfzip('-z', @zip_file, '-p', add).first
    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started

    assert_equal 10_300, zip_entries.size
    assert_operator elapsed, :<, 5, "appending 300 files to a 10k-entry archive took #{elapsed.round(1)}s"
  end
end
